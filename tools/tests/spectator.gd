extends Node
## Spectating on a real World with the base game: who counts as playing once players die or join late, what
## a reconnecting player gets, the player.spectating hook, and on the client side whom the camera watches,
## what the camera, the HUD and the tags show. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/spectator.gd

const NOBODY := {"kind": "none"}
const DT := 1.0 / 60.0

## Tests run in parallel: temporary files are named after the process.
var _path := "user://spectator_test_%d.cfg" % OS.get_process_id()
var _world: World
var _frames := 0
var _failed := 0
## Contexts of player.spectating.
var _spectating: Array[Dictionary] = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings of new abilities.
	Settings.load_file(_path)
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	Hooks.on("player.spectating", func(ctx: Dictionary) -> void: _spectating.append(ctx.duplicate()))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)
	# Amounts are checked against the whole of what is paid.
	Dials.set_rule("gold_income", 1.0, "console")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_death()
	_check_late_join()
	_check_reconnect()
	_check_new_run()
	await _check_client()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	print("[test] spectator: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_death() -> void:
	var a := _join(1, "A")
	var b := _join(2, "B")
	var c := _join(3, "C")
	_world.run_time = 120.0
	var three := _world._compute_difficulty()
	_kill(b)
	_check("the dead do not count as living", _world.alive_player_count(), 2)
	_check("... are no target", _world.alive_player_targets().map(func(t: Array) -> int: return t[0]), [1, 3])
	_check("... but the run gets no easier", _world._compute_difficulty(), three)
	_check("player.spectating fired", _spectating.map(func(x: Dictionary) -> Array: return [x.player.id, x.reason]),
		[[2, "died"]])
	var gold := [a.gold, b.gold, c.gold]
	_world._share_gold(30.0)
	_check("gold goes to the living only", [a.gold - gold[0], b.gold - gold[1], c.gold - gold[2]], [15.0, 0.0, 15.0])

	_check("a spectator sees the world around the lowest id at first", _world.spectators.viewpoint(b), a)
	_world.spectators.watch(b, 3)
	_check("... then around whom it watches", _world.spectators.viewpoint(b), c)
	_world.spectators.watch(a, 3)
	_check("a living player around itself", _world.spectators.viewpoint(a), a)
	_world.spectators.watch(b, 99)
	_check("an unknown target is ignored", _world.spectators.viewpoint(b), c)
	_kill(c)
	_check("the watched one dies: around the next", _world.spectators.viewpoint(b), a)

	# A dead player's input does nothing.
	var at := b.position
	b.receive_input([[1, 0.0, -1.0, 1.0, 0.0, NetConst.BTN_JUMP | NetConst.BTN_INTERACT, [], 0]])
	b.server_tick(DT)
	_check("a dead player does not move", Vector2(b.position.x, b.position.z), Vector2(at.x, at.z))

	_check("revive", _world.revive_player(_ref(b), _ref(a)), true)
	_check("... back among the living", [b.alive, b.waiting, _world.alive_player_count()], [true, false, 2])
	_check("... and sees the world around itself", _world.spectators.viewpoint(b), b)
	_world.revive_player(_ref(c), _ref(a))

	_spectating.clear()
	var revive := func(ctx: Dictionary) -> void: _world.revive_player(ctx.player)
	Hooks.on("player.died", revive)
	_kill(b)
	Hooks.off("player.died", revive)
	_check("revived at once: never a spectator", _spectating.size(), 0)


func _check_late_join() -> void:
	_world._reset_run()
	_world.run_time = Dials.of("late_join_grace")
	var early := _join(4, "Early")
	_check("within the grace: spawns alive", [early.alive, early.waiting], [true, false])
	_world.run_time = Dials.of("late_join_grace") + 1.0
	_spectating.clear()
	var living := _world.alive_player_count()
	var harder := _world._compute_difficulty()
	var late := _join(5, "Late")
	_check("after it: watches, with no body", [late.alive, late.waiting, late.hp], [false, true, 0.0])
	_check("... not counted", [_world.alive_player_count(), _world._compute_difficulty()], [living, harder])
	_check("... no target", _world.alive_player_targets().any(func(t: Array) -> bool: return t[0] == 5), false)
	_check("... announced", _spectating.map(func(x: Dictionary) -> String: return x.reason), ["joined"])
	_check("can be revived", _world.revive_player(_ref(late), _ref(early)), true)
	_check("... with a body and abilities", [late.alive, late.waiting, late.ability_state.is_empty()], [true, false, false])

	_world.spectators.late_join_grace = 1000.0
	_check("the grace can be changed", _join(6, "Slow").alive, true)
	_world.spectators.late_join_grace = -1.0  # the rule again
	for id in [4, 5, 6]:
		_leave(id)

	# A server that has waited, empty, for long: whoever comes first plays.
	for p: Player in _world.players.values():
		_leave(p.peer_id)
	_world._reset_run()
	_world.run_time = 500.0
	_check("the first of a run plays whatever the clock says", _join(7, "First").alive, true)
	_world.run_time = 530.0
	_check("... the grace counts from then", _join(8, "Second").alive, true)
	_world.run_time = 561.0
	_check("... and ends", _join(9, "Third").alive, false)


func _check_reconnect() -> void:
	var first: Player = _world.players[7]
	var second: Player = _world.players[8]
	first.gold = 77.0
	_leave(7)
	var back := _join(10, "First")
	_check("a living player returns alive after the grace", [back.alive, back.gold], [true, 77.0])
	_kill(second)
	_leave(8)
	_spectating.clear()
	var dead := _join(11, "Second")
	_check("a dead one returns dead", [dead.alive, dead.waiting], [false, false])
	_check("... spectating again", _spectating.map(func(x: Dictionary) -> String: return x.reason), ["rejoined"])
	_leave(9)
	var third := _join(12, "Third")
	_check("a late one returns still waiting", [third.alive, third.waiting], [false, true])


func _check_new_run() -> void:
	_world._reset_run()
	_check("the next run: everybody plays", _world.players.values().all(
		func(p: Player) -> bool: return p.alive and not p.waiting and p.hp > 0.0), true)
	_world.run_time = 10.0
	_check("... and its own grace runs from its start", _join(13, "Fourth").alive, true)
	for p: Player in _world.players.values():
		_leave(p.peer_id)
	_world.paused = false


## The client's side, on the same World: players with visuals, one of them local.
func _check_client() -> void:
	_world._reset_run()
	_world.run_time = 0.0
	var me := _visual_player(1, "Me", true, Vector3(0.0, 50.0, 0.0))
	var a := _visual_player(2, "A", false, Vector3(20.0, 50.0, 0.0))
	var b := _visual_player(3, "B", false, Vector3(0.0, 50.0, 30.0))
	var c := _visual_player(4, "C", false, Vector3(-25.0, 50.0, 0.0))
	_world.local_player = me
	var view := Spectator.new(_world)
	_world.spectator = view
	var told: Array = []
	view.target_changed.connect(func(id: int) -> void: told.append(id))
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	_world.is_server = false  # players draw themselves on a client only

	view.update()
	me._process(DT)
	var own := me.camera_rig.global_transform
	_check("alive: watches nobody", [view.active(), told], [false, []])
	_check("... and keeps the own view", _world.view_player(), me)

	me.alive = false
	me.hp = 0.0
	view.update()
	_check("dead: watches the first teammate", [view.target_id, _world.view_player()], [2, a])
	me._process(DT)
	_check("... the camera on its way there", me.camera_rig.global_position.distance_to(own.origin) < 5.0, true)
	_settle(me)
	_check("... and then behind them", me.camera_rig.global_position.distance_to(
		PlayerMotor.aim_origin(a.visual.global_position, view.yaw)) < 0.01, true)
	var turned := view.yaw
	me.look(Vector2(100.0, 0.0))
	_check("the mouse turns the camera, not the body", [view.yaw != turned, me.yaw], [true, 0.0])

	view.cycle(1)
	_check("to the next", view.target_id, 3)
	view.cycle(1)
	view.cycle(1)
	_check("... round to the first", view.target_id, 2)
	view.cycle(-1)
	_check("... and back", view.target_id, 4)
	view.cycle(-1)
	_check("one back", view.target_id, 3)
	b.alive = false
	view.update()
	_check("the watched one dies: the next", view.target_id, 4)
	view.cycle(1)
	_check("the dead are skipped", view.target_id, 2)
	_world.players.erase(2)
	view.update()
	_check("the watched one leaves: the next", view.target_id, 4)
	_check("the server hears each change", told, [2, 3, 4, 2, 4, 3, 4, 2, 4])
	_world.players[2] = a

	var frame := me._sample_input(DT)
	_check("a spectator's input is empty", [frame[1], frame[2], frame[5], frame[6]], [0.0, 0.0, 0, []])

	c.hp = 40.0
	c.gold = 77.0
	_world.set_character(me, "navij")
	_world.set_character(c, "hex")
	c.items["armor_plate"] = 2
	for p: Player in [me, c]:
		p.recompute_stats()
		Abilities.sync(p.ability_state, p.items)
	c.hp = 40.0
	await get_tree().process_frame
	hud._process(DT)
	var panel := hud.spectator_panel
	_check("the HUD says who is watched", panel.visible and panel._watched.text.ends_with("C"), true)
	_check("... and shows their health and gold", [hud._hp_label.text, hud._hp_max_label.text, hud._gold_label.text],
		["40", "/ %d" % roundi(c.stats.max_health), tr("HUD_GOLD") % 77])
	_check("... in the vitals and with the abilities, but no crosshair", [hud._own.all(func(x: Control) -> bool: return x.visible),
		hud._aim.visible], [true, false])
	var abilities := func(p: Player) -> Array: return p.ability_state.keys()
	_check("... which are theirs", [hud._slots.keys(), hud._slots.keys() != abilities.call(me)], [abilities.call(c), abilities.call(c).size() > 3])
	_check("... with no keys to press", hud._slots.values().all(func(s: HudWidgets.AbilitySlot) -> bool: return s._key == ""), true)
	var cards := func() -> int: return hud._items_box.get_children().filter(
		func(x: Node) -> bool: return not x.is_queued_for_deletion()).size()
	_check("... and their cards", cards.call(), Content.visible_items(c.items).size())
	c.items["mainspring" if Content.items.has("mainspring") else Content.items.keys()[0]] = 1
	hud._process(DT)
	_check("a card they find shows at once", cards.call(), Content.visible_items(c.items).size())
	c.hp = 30.0
	c.gold = 100.0
	hud._process(DT)
	_check("a hit on them is felt, their gold comes in", [hud._combat_left > 0.0, (hud._purses[""] as PurseCount).gained()], [true, 23])
	view.cycle(1)
	hud._combat_left = 0.0
	hud._process(DT)
	_check("another watched: their screen, and nothing of the difference is news", [hud._hp_label.text, hud._combat_left,
		(hud._purses[""] as PurseCount).gained()], [str(ceili(a.hp)), 0.0, 0])
	view.cycle(-1)
	c.hp = 40.0
	hud._process(DT)
	hud._sheet_on = true
	Settings.values.toggle_sheet = true
	hud._process(DT)
	_check("the sheet is theirs too, with nothing to drop", [hud._sheet.visible, hud._sheet._player, hud._sheet._drop_hint.visible],
		[true, c, false])
	await _check_sheet_players(hud, view, me, a, b, c)
	hud._sheet_on = false
	hud._process(DT)
	_check("the list shows who is dead", (hud._team[3].state as Label).text, "ПОГИБ")
	_check("... and marks the watched one", (hud._team[4].name as Label).text, "▶ C")
	b.snaps = [[0.0, Vector3.ZERO, 0.0, 0.0]]
	b._process(DT)
	b._process(DT)
	_check("the dead one's body is there to be revived", b.visual.visible, true)
	_check("... playing its death", String(b.animator.player.assigned_animation).begins_with("death")
		and b.visual.global_basis.y.y > 0.99, true)
	_check("... with the name over it", b._tag.global_position.y > 0.8, true)
	var hero := b.animator
	b.animator = null
	b._process(DT)
	_check("one with no death to play lies on its back", absf(b.visual.global_basis.y.y) < 0.01
		and b.visual.global_basis.z.y < -0.99, true)
	_check("... with the name over it", b._tag.global_position.y > 0.8, true)
	b.animator = hero
	b.revive_progress = 0.4
	me.revive_progress = 0.25
	hud._process(DT)
	_check("the list shows the revival", (hud._team[3].state as Label).text, "ПОДНИМАЮТ: 40%")
	_check("... and the panel the player's own", panel._title.text, "ВАС ПОДНИМАЮТ: 25%")
	me.revive_progress = 0.0
	var b_at := b.position
	b.position = c.position
	_check("the hint at a body", InteractHint.text(_world, c), "[E] Удерживать: поднять %s" % b.player_name)
	b.position = b_at
	b.revive_progress = 0.0
	b.waiting = true
	hud._process(DT)
	b._process(DT)
	c._process(DT)
	_check("... and who only watches", (hud._team[3].state as Label).text, "НАБЛЮДАЕТ")
	_check("a late one has no body", b.visual.visible, false)
	_check("the tag over a head has the name and health", c._tag.text, "C\n40 / %d" % roundi(c.stats.max_health))

	var away := me.camera_rig.global_position
	me.alive = true
	me.hp = 50.0
	view.update()
	me._process(DT)
	_check("revived: the camera does not jump back", me.camera_rig.global_position.distance_to(away) < 5.0, true)
	_settle(me)
	_check("... and ends at the hero",
		me.camera_rig.global_position.distance_to(PlayerMotor.aim_origin(me.position, me.yaw)) < 0.01, true)
	hud._process(DT)
	_check("... with the own HUD back", [panel.visible, hud._own.all(func(x: Control) -> bool: return x.visible),
		hud._aim.visible, hud._slots.keys(), hud._hp_label.text], [false, true, true, me.ability_state.keys(), "50"])

	me.alive = false
	a.alive = false
	c.alive = false
	view.update()
	_check("nobody to watch: the own view", [view.active(), _world.view_player()], [false, me])
	hud._process(DT)
	_check("... and no vitals", hud._own.any(func(x: Control) -> bool: return x.visible), false)
	_world.is_server = true


## The open sheet turns to anybody's, to be looked at only; the bar goes with it, the health stays the watched one's.
## `me` is dead and watches `c`; `b` is dead as well.
func _check_sheet_players(hud: Hud, view: Spectator, me: Player, a: Player, b: Player, c: Player) -> void:
	var sheet := hud._sheet
	c.items.armor_plate = 3
	a.items = {"armor_plate": 1}
	_world.set_character(a, "navij")
	a.recompute_stats()
	Abilities.sync(a.ability_state, a.items)
	a.gold = 5.0
	me.gold = 9.0
	hud._process(DT)
	_check("with others, the sheet says whose it is", [sheet._switcher.visible, sheet._who.text, sheet._place.text],
		[true, "C", "(4/4)"])
	var vitals := [hud._hp_label.text, hud._gold_label.text]
	var cells := func() -> Array: return sheet._cells.values()
	var bar := func() -> Array: return hud._slots.keys()
	hud._combat_left = 0.0
	hud.cycle_sheet(1)
	hud._process(DT)
	_check("on to one's own, round the end", [hud.sheet_player(), sheet._player, sheet._place.text], [me, me, "(1/4)"])
	_check("... with one's own purse and bar", [sheet._gold.text, bar.call()], [tr("HUD_GOLD") % 9, me.ability_state.keys()])
	sheet._arrows[1].pressed.emit()
	hud._process(DT)
	_check("the arrow goes on", [hud.sheet_player(), sheet._who.text, sheet._gold.text], [a, "A", tr("HUD_GOLD") % 5])
	_check("... with their cards and abilities", [cells.call(), bar.call()],
		[Content.visible_items(a.items).keys(), a.ability_state.keys()])
	_check("... to look at only", [sheet._drop_hint.visible, sheet._drop_text("armor_plate"),
		hud._slots.values().all(func(s: HudWidgets.AbilitySlot) -> bool: return s._key == "")], [false, "", true])
	_check("... the health and the purse of the HUD still the watched one's", [hud._hp_label.text, hud._gold_label.text], vitals)
	_check("... and nothing of the difference is news", [hud._combat_left, (hud._purses[""] as PurseCount).gained(),
		hud._slots.values().any(func(s: HudWidgets.AbilitySlot) -> bool: return s._snap > 0.0)], [0.0, 0, false])
	a.items[Content.items.keys().filter(func(id: String) -> bool: return not Content.items[id].hidden)[1]] = 1
	hud._process(DT)
	_check("a card they find while looked at shows", cells.call().size(), Content.visible_items(a.items).size())
	view.cycle(1)
	hud._process(DT)
	_check("the camera moves on: the one chosen stays", [view.target_id != 4, sheet._player], [true, a])
	view.cycle(-1)
	hud.cycle_sheet(1)
	hud._process(DT)
	_check("the dead are listed, and it says so", [sheet._player, sheet._state.visible, sheet._state.text],
		[b, true, "ПОГИБ"])
	hud.cycle_sheet(-1)
	_world.players.erase(2)
	hud._process(DT)
	_check("the one shown leaves: back to the watched one", [sheet._player, sheet._place.text, bar.call()],
		[c, "(3/3)", c.ability_state.keys()])
	_world.players[2] = a
	hud.cycle_sheet(-1)
	view.cycle(1)
	hud._process(DT)
	view.cycle(-1)
	hud._sheet_on = false
	hud._process(DT)
	_check("closed: the bar is the watched one's again", [bar.call(), hud._sheet_pick], [c.ability_state.keys(), 0])
	hud._sheet_on = true
	hud._process(DT)
	_check("... and it opens on them", sheet._player, c)
	view.cycle(1)
	hud._process(DT)
	_check("with nobody chosen the sheet follows the camera", sheet._player, hud.seen_player())
	view.cycle(-1)

	_world.teams.active = true
	_world.teams.of = {1: "t_red", 2: "t_red", 3: "t_blue", 4: "t_blue"}
	view.update()
	hud._process(DT)
	_check("another team's health is not told: not listed", [hud.sheet_players(), sheet._place.text], [[1, 2], "(1/2)"])
	_world.teams.of = {1: "t_red", 2: "t_blue", 3: "t_blue", 4: "t_blue"}
	view.update()
	hud._process(DT)
	_check("... and alone there is nothing to switch", [hud.sheet_players(), sheet._switcher.visible], [[1], false])
	_world.teams.active = false
	_world.teams.of = {}
	view.cycle(1)
	while view.target_id != 4:
		view.cycle(1)
	hud._process(DT)


# --- Helpers -------------------------------------------------------------------

func _join(peer: int, pname: String) -> Player:
	return _world._join_player(peer, pname, "")


func _leave(peer: int) -> void:
	_world._on_peer_left(peer, _world.players[peer].player_name)


func _visual_player(peer: int, pname: String, local: bool, at: Vector3) -> Player:
	var p := Player.new()
	p.setup(_world, peer, pname, local, true)
	_world.add_child(p)
	_world.players[peer] = p
	p.set_process(false)
	p.teleport(at)
	p.snaps.append([0.0, at, 0.0, 0.0])
	if not local:
		p.visual.global_position = at
	return p


## Draws the camera until it has arrived.
func _settle(p: Player) -> void:
	for i in 60:
		p._process(DT)


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _kill(p: Player) -> void:
	Combat.deal(_world, NOBODY, _ref(p), 100000.0, "pure", 0.0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
