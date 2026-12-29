extends Node
## The terminal and the exchanger (mods/core/trade.gd): where they stand, what the terminal sells and at what price,
## who gets what, what the exchanger takes and gives, the refusals, the hooks, and the panel of choices. The server's
## side on a world of its own; trade_net does it over the network. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/trade.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	InputSetup.apply()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_placed()
	_check_terminal()
	_check_exchanger()
	_check_safety()
	_check_panel()
	await _check_pad()
	await _check_fit()
	print("[test] trade: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_placed() -> void:
	if _world.objects.list.is_empty():
		_world.objects.spawn()
	var counts := {}
	for o: Dictionary in _world.objects.list.values():
		counts[o.kind] = int(counts.get(o.kind, 0)) + 1
	_check("two terminals and an exchanger on the map", [counts.get("terminal", 0), counts.get("exchanger", 0)], [2, 1])
	for id: String in ["terminal", "exchanger"]:
		var def: MapObjectDef = Content.map_objects[id]
		_check("%s: has its model, texts and a sound" % id,
			[Models.mesh(def.model) != null, Describe.t(def.name_key) != def.name_key,
				Describe.t("OBJECT_%s_DESC" % id.to_upper()).begins_with("OBJECT_"), def.sound], [true, true, false, "trade_use"])


func _check_terminal() -> void:
	var a := _player(1)
	var b := _player(2)
	var object := _place("terminal", Vector3(0, 0, 10))
	a.position = object.pos + Vector3(1.5, 0, 0)
	b.position = a.position
	a.gold = 0.0
	_world.objects.use(a, object)
	var offers: Array = object.state.offers
	_check("a use costs nothing and opens the panel", [a.gold, object.tries, _world.objects.last_panel],
		[0.0, 0, [object.id, 1]])
	_check("three different cards", [offers.size(), _unique(offers.map(func(o: Array) -> String: return o[0])).size()], [3, 3])
	var chest_cards: Array = offers.filter(func(o: Array) -> bool:
		var def: ItemDef = Content.items[o[0]]
		return def.chest_allowed and def.pack != "")
	_check("... all from chests", chest_cards.size(), 3)
	_world.objects.use(a, object)
	_check("opening again changes nothing", str(object.state.offers), str(offers))

	var price := MapObjects.price(offers[0][1], _world.difficulty)
	_check("without the gold there is no sale", [_world.objects.choose(a, object.id, 0), a.items.get(offers[0][0], 0)],
		["HUD_NOT_ENOUGH_GOLD", 0])
	_world.difficulty = 3.0
	_check("the difficulty does not make it dearer", MapObjects.price(offers[0][1], _world.difficulty), offers[0][1])
	_world.difficulty = 1.0
	a.bought = {"chest": 10}
	var rows: Array = Content.map_objects.terminal.choices.call(_world, a, object)
	_check("... and with every chest bought, as a chest does", rows[0].cost, roundi(offers[0][1] * (1.0 + MapObjects.price_rise(10))))
	a.bought = {}
	for key: Variant in [-1, 3, "0", null, 1.5]:
		_check("a made up choice %s is refused" % str(key), _world.objects.choose(a, object.id, key), "HUD_TRADE_GONE")
	a.gold = 1000.0
	b.gold = 1000.0
	_check("bought", _world.objects.choose(a, object.id, 0), "")
	_check("... the card is the buyer's, the price is paid", [a.items.get(offers[0][0], 0), a.gold], [1, 1000.0 - price])
	_check("... everybody sees who took it", object.state.offers[0][2], a.player_name)
	_check("nobody buys it twice", [_world.objects.choose(b, object.id, 0), b.gold], ["HUD_TRADE_GONE", 1000.0])
	_check("another player buys another", _world.objects.choose(b, object.id, 1), "")
	b.position = object.pos + Vector3(20, 0, 0)
	_check("not from across the map", _world.objects.choose(b, object.id, 2), "HUD_TRADE_GONE")
	b.position = object.pos + Vector3(1.5, 0, 0)
	var stop := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("object.choose", stop)
	_check("object.choose can stop it", _world.objects.choose(b, object.id, 2), "HUD_TRADE_GONE")
	Hooks.off("object.choose", stop)
	var shut := Content.map_objects.terminal as MapObjectDef
	var open := shut.can_use
	shut.can_use = func(_w: World, _p: Player, _o: Dictionary) -> String: return "HUD_NO_MANA"
	_check("what may not be used may not be chosen from either",
		[_world.objects.choose(b, object.id, 2), object.used], ["HUD_NO_MANA", false])
	shut.can_use = open
	object["busy"] = true
	_check("... nor what is busy", _world.objects.choose(b, object.id, 2), "HUD_OBJECT_BUSY")
	object.erase("busy")
	_check("still open with one card left", object.used, false)
	_world.objects.choose(b, object.id, 2)
	_check("sold out, it is spent", [object.used, _world.objects.choose(a, object.id, 2)], [true, "HUD_TRADE_GONE"])

	var cheap := func(ctx: Dictionary) -> void:
		ctx.offers = [["armor_plate", 1.0, ""]]
	Hooks.on("trade.offers", cheap)
	var other := _place("terminal", Vector3(0, 0, 20))
	a.position = other.pos
	_world.objects.use(a, other)
	_check("trade.offers changes what is sold", other.state.offers, [["armor_plate", 1.0, ""]])
	Hooks.off("trade.offers", cheap)


func _check_exchanger() -> void:
	var p := _player(1)
	var object := _place("exchanger", Vector3(0, 0, 30))
	p.position = object.pos + Vector3(1.5, 0, 0)
	p.items = Content.innate_items()
	p.items.merge(Content.character(p.character).items, true)
	p.items["armor_plate"] = 3
	p.recompute_stats()
	p.gold = 1000.0
	_world.objects.use(p, object)
	var rows: Array = Content.map_objects.exchanger.choices.call(_world, p, object)
	_check("only cards that may be passed on are taken", rows.map(func(r: Dictionary) -> String: return r.key), ["armor_plate"])
	for key: Variant in ["skill_dash", "spear", "no_such_item", 0, "plasma_capacitor_x"]:
		_check("%s is not taken" % str(key), _world.objects.choose(p, object.id, key), "HUD_TRADE_GONE")
	var before := p.items.duplicate()
	var cost := _world.objects.cost_of(object)
	_check("a copy goes", _world.objects.choose(p, object.id, "armor_plate"), "")
	var got: Array = p.items.keys().filter(func(id: String) -> bool: return p.items[id] != before.get(id, 0) and id != "armor_plate")
	_check("... for one other card", [p.items.armor_plate, got.size()], [2, 1])
	if got.size() == 1:
		_check("... of the same rarity", (Content.items[got[0]] as ItemDef).rarity, "white")
	_check("... at the price", p.gold, 1000.0 - cost)
	_check("the next exchange costs more", _world.objects.cost_of(object) > cost, true)
	p.items["armor_plate"] = 5
	for i in 3:
		_world.objects.choose(p, object.id, "armor_plate")
	_check("four exchanges and it is spent", [object.used, p.items.armor_plate], [true, 2])


## Nothing hurts a player in the panel for a while, and for a shorter one after it, at the first visit only.
func _check_safety() -> void:
	var a := _player(1)
	var b := _player(2)
	var first := _place("terminal", Vector3(0, 0, 60))
	var second := _place("exchanger", Vector3(0, 0, 70))
	for p: Player in [a, b]:
		p.hp = p.stats["max_health"]
		p.motor["invuln_time"] = 0.0
	_check("before the visit a blow hurts", _hurts(a), true)
	_world.objects.use(a, first)
	_check("the first visit is safe for 10 s", [a.motor["invuln_time"], _hurts(a)], [10.0, false])
	_check("... for the visitor alone", [b.motor["invuln_time"], _hurts(b)], [0.0, true])
	_world.objects.leave(a, second.id)
	_check("the closing of another panel is not its own", a.motor["invuln_time"], 10.0)
	_wait(a, 2.0)
	_world.objects.leave(a, first.id)
	_check("closed early, 3 s are left", [a.motor["invuln_time"], _hurts(a)], [3.0, false])
	_wait(a, 1.0)
	_world.objects.leave(a, first.id)
	_check("told of the closing twice, it gives nothing more", a.motor["invuln_time"], 2.0)
	_wait(a, 2.0)
	_check("then a blow hurts again", _hurts(a), true)
	_world.objects.use(a, first)
	_check("the second visit is not safe", [a.motor["invuln_time"], _hurts(a)], [0.0, true])
	_world.objects.leave(a, first.id)
	_check("... nor is what follows it", a.motor["invuln_time"], 0.0)
	_world.objects.use(b, first)
	_check("another player's first visit is", b.motor["invuln_time"], 10.0)

	_world.objects.use(a, second)
	_check("so is the first to another structure", a.motor["invuln_time"], 10.0)
	_wait(a, 12.0)
	_check("the safety inside runs out", _hurts(a), true)
	_world.objects.leave(a, second.id)
	_check("... and leaving still gives its 3 s", a.motor["invuln_time"], 3.0)

	_world.objects.use(b, second)
	_wait(b, 1.0)
	var third := _place("terminal", Vector3(0, 0, 80))
	_world.objects.use(b, third)
	_world.objects.leave(b, second.id)
	_check("a panel opened over another: the late word of the old one takes nothing", b.motor["invuln_time"], 10.0)
	_world.objects.leave(b, third.id)

	a.motor["invuln_time"] = 20.0
	var fourth := _place("terminal", Vector3(0, 0, 90))
	_world.objects.use(a, fourth)
	_wait(a, 5.0)
	_world.objects.leave(a, fourth.id)
	_check("a longer safety of another source stays", a.motor["invuln_time"], 15.0)
	a.motor["invuln_time"] = 0.0

	var def: MapObjectDef = Content.map_objects.terminal
	def.safe_inside = 0.0
	def.safe_after = 0.0
	var fifth := _place("terminal", Vector3(0, 0, 100))
	_world.objects.use(a, fifth)
	var inside: float = a.motor["invuln_time"]
	_world.objects.leave(a, fifth.id)
	_check("a mod can switch it off", [inside, a.motor["invuln_time"]], [0.0, 0.0])
	def.safe_inside = 10.0
	def.safe_after = 3.0
	b.motor["invuln_time"] = 0.0


func _check_panel() -> void:
	var p := _player(1)
	var object := _place("terminal", Vector3(0, 0, 40))
	p.position = object.pos + Vector3(1.5, 0, 0)
	p.gold = 45.0
	p.items = {}
	_world.objects.use(p, object)
	_world.local_player = p
	var panel := TradePanel.new()
	panel.world = _world
	panel.object_id = object.id
	add_child(panel)
	var cards := panel.cards.get_children()
	_check("a card for each offer", cards.size(), 3)
	_check("... each a button the keyboard can reach",
		cards.all(func(c: Node) -> bool: return c is Button and (c as Button).focus_mode == Control.FOCUS_ALL), true)
	_check("the first holds the focus", get_viewport().gui_get_focus_owner() == cards[0], true)
	var told := func(c: Node) -> bool:
		return c.find_child("Name", true, false) != null and c.find_child("Price", true, false) != null
	_check("... and each says its name and price", cards.all(told), true)
	var lacking := func(c: Node) -> bool:
		var price: int = panel.rows[c.get_index()].cost
		var says := c.find_child("Lacking", true, false) as Label
		return (says != null) == (price > 45) and (says == null or str(price - 45) in says.text)
	_check("... and how much gold is missing, if any", cards.all(lacking), true)
	_check("the panel is no higher than its cards need", panel._scroll.custom_minimum_size.y,
		panel.cards.get_combined_minimum_size().y)
	object.state.offers[1][2] = "Кто-то"
	(cards[1] as Control).grab_focus()
	panel.refresh()
	cards = panel.cards.get_children()
	_check("a sold card says so", (cards[1].find_child("Note", true, false) as Label).text, "Продано: Кто-то".to_upper()
		if (cards[1].find_child("Note", true, false) as Label).uppercase else "Продано: Кто-то")
	_check("... and the focus stays where it was", get_viewport().gui_get_focus_owner() == cards[1], true)
	var esc := InputEventAction.new()
	esc.action = "toggle_mouse"
	esc.pressed = true
	panel._input(esc)
	_check("Esc closes it", panel.is_queued_for_deletion(), true)
	var held := TradePanel.new()
	held.world = _world
	held.object_id = object.id
	add_child(held)
	Input.action_press("interact")
	held.close()
	held._process(0.1)
	_check("closed with the interact key, it waits for the key to be let go",
		[held.visible, held.is_queued_for_deletion()], [false, false])
	Input.action_release("interact")
	held._process(0.1)
	_check("... and then goes", held.is_queued_for_deletion(), true)
	_world.local_player = null


## The panel with a gamepad alone: the d-pad goes over the cards, B closes it, and the hero gets no crouch out of it.
func _check_pad() -> void:
	TestPad.plug()
	var pad := Gamepad.ensure_added(self)
	var p := _player(1)
	var object := _place("terminal", Vector3(0, 0, 45))
	p.position = object.pos + Vector3(1.5, 0, 0)
	p.gold = 45.0
	p.items = {}
	_world.objects.use(p, object)
	_world.local_player = p
	var panel := TradePanel.new()
	panel.world = _world
	panel.object_id = object.id
	add_child(panel)
	for i in 3:
		await get_tree().process_frame
	_check("it is the gamepad's screen", pad.nav.top() == panel, true)
	TestPad.tap(JOY_BUTTON_DPAD_RIGHT)
	await get_tree().process_frame
	_check("the d-pad goes to the next card", get_viewport().gui_get_focus_owner() == panel.cards.get_child(1), true)
	TestPad.tap(JOY_BUTTON_B)
	await get_tree().process_frame
	_check("B closes it", not is_instance_valid(panel) or panel.is_queued_for_deletion(), true)
	_check("... and the hero gets no crouch out of it", Gamepad.taken("crouch"), true)
	pad.queue_free()
	_world.local_player = null


## Every card a chest gives, at its longest, stays inside its card of the panel.
func _check_fit() -> void:
	var p := _player(1)
	var object := _place("terminal", Vector3(0, 0, 50))
	p.position = object.pos
	object.state = {"offers": []}
	for def: ItemDef in Content.items.values():
		if def.chest_allowed and def.pack != "":
			object.state.offers.append([def.id, 100.0, "Очень длинное имя игрока"])
	p.items = {}
	_world.local_player = p
	var panel := TradePanel.new()
	panel.world = _world
	panel.object_id = object.id
	add_child(panel)
	for i in 3:
		await get_tree().process_frame
	var tall: Array = []
	for card: Control in panel.cards.get_children():
		var box := card.get_child(0) as Control
		if box.get_combined_minimum_size().y > card.size.y:
			tall.append("%s %d" % [(box.find_child("Name", true, false) as Label).text, box.get_combined_minimum_size().y])
	_check("the text of every card fits its card", tall, [])
	panel.close()
	_world.local_player = null


# --- Helpers -----------------------------------------------------------------

## Whether a blow takes health from the player, who gets it back.
func _hurts(p: Player) -> bool:
	var before := p.hp
	Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "player", "id": p.peer_id}, 1.0, "pure", 0.0)
	var hurt := p.hp < before
	p.hp = before
	return hurt


## The match and the player's own timers go on.
func _wait(p: Player, seconds: float) -> void:
	_world.run_time += seconds
	p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]) - seconds, 0.0)


func _player(peer: int) -> Player:
	var p: Player = _world.players.get(peer)
	if p == null:
		p = _world._create_player(peer, "T%d" % peer, false, Vector3.ZERO)
		_world.set_character(p, "navij")
	return p


func _place(kind: String, at: Vector3) -> Dictionary:
	at.y = _world.level.height_at(at.x, at.z)
	return _world.objects.list[_world.objects.add(kind, at)]


func _unique(values: Array) -> Array:
	var out: Array = []
	for v: Variant in values:
		if v not in out:
			out.append(v)
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
