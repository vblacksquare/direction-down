extends Node
## Where the client's screens meet: the character sheet under the in-game menu and the end screen, settings
## closed by the screen beneath them going away, a character only looked at in the lobby, damage numbers
## left behind by a match, key hints after rebinding, a packed mod's icon. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/screens.gd

var _world: World
var _frames := 0
var _failed := 0
## Tests run in parallel: temporary files are named after the process.
var _path := "user://screens_test_%d.cfg" % OS.get_process_id()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for whatever is saved on the way (key bindings of new abilities).
	Settings.load_file(_path)
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	await _check_sheet()
	await _check_switcher()
	var window := get_window().size
	get_window().size = Vector2i(1152, 648)
	await _check_levels()
	await _check_hover()
	await _check_cursor_key()
	get_window().size = window
	await _check_settings_saved()
	await _check_looked_at_character()
	await _check_damage_numbers()
	_check_key_hints()
	_check_pause()
	_check_packed_icon()
	await _check_full_bars()
	await _check_mod_warning()
	_check_packed_model()
	_remove(_path)
	print("[test] screens: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The sheet is for the match: it neither shows nor takes input under the in-game menu or the end screen.
func _check_sheet() -> void:
	Net.accepted_peers[1] = "Me"
	var me := _world._create_player(1, "Me", true, _world.level.player_spawn_point(_world.rng))
	_world.set_character(me, "")
	_world.give_item(me, "armor_plate")
	me.hp = me.stats["max_health"]
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	var dropped: Array = []
	hud._sheet.drop_requested.connect(func(id: String) -> void: dropped.append(id))
	var drop := InputEventAction.new()
	drop.action = "drop_item"
	drop.pressed = true
	Input.action_press("stat_sheet")
	await get_tree().process_frame
	hud._process(0.016)
	_check("Tab opens the sheet", hud._sheet.visible, true)
	Input.action_release("stat_sheet")
	hud._process(0.016)
	_check("... and it stays when the key is let go", hud._sheet.visible, true)
	_check("... with the drop hint", hud._sheet._drop_hint.visible, true)
	await get_tree().process_frame
	hud._sheet.hover(_center_of(hud._sheet, "armor_plate"))
	hud._sheet._input(drop)
	_check("... and G asks to drop what is under the cursor", dropped, ["armor_plate"])
	hud._sheet.hover(Vector2(2, 2))
	hud._sheet._input(drop)
	_check("over nothing it drops nothing", dropped, ["armor_plate"])
	dropped.clear()
	me.alive = false
	hud._sheet.visible = false
	hud._process(0.016)
	_check("a spectator has nothing to drop", [hud._sheet.visible, hud._sheet._drop_hint.visible], [true, false])
	me.alive = true
	hud.menu_open = true
	hud._process(0.016)
	hud._sheet._input(drop)
	_check("not under the in-game menu", [hud._sheet.visible, dropped], [false, []])
	Input.action_release("stat_sheet")
	hud.menu_open = false
	hud._process(0.016)
	_check("... nor back by itself after it", hud._sheet.visible, false)
	await _tab(hud)
	_check("Tab opens it again", hud._sheet.visible, true)
	await _tab(hud)
	_check("... and closes it", hud._sheet.visible, false)
	await _tab(hud)
	_world.run_over = true
	hud._process(0.016)
	hud._sheet._input(drop)
	_check("not under the end screen", [hud._sheet.visible, dropped], [false, []])
	_world.run_over = false
	Input.action_release("stat_sheet")
	remove_child(hud)
	hud.queue_free()


## The keys, the gamepad's shoulders and the arrows turn the sheet to another player's, only while there is one.
func _check_switcher() -> void:
	var me: Player = _world.players[1]
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	await _tab(hud)
	var sheet := hud._sheet
	_check("alone: no arrows", sheet._switcher.visible, false)
	var press := func(e: InputEvent) -> void:
		e.pressed = true
		sheet._input(e)
		hud._process(0.016)
		e.pressed = false
		Input.parse_input_event(e)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_RIGHT
	var shoulder := InputEventJoypadButton.new()
	shoulder.button_index = JOY_BUTTON_LEFT_SHOULDER
	press.call(shoulder.duplicate())
	_check("... and the shoulder is left to the game", Gamepad.taken("pad_wheel"), false)

	Net.accepted_peers[2] = "Other"
	var other := _world._create_player(2, "Other", false, me.position)
	_world.set_character(other, "")
	_world.give_item(other, "armor_plate")
	hud._process(0.016)
	_check("with another: arrows, the sheet still one's own", [sheet._switcher.visible, sheet._player, sheet._place.text],
		[true, me, "(1/2)"])
	press.call(key.duplicate())
	_check("the key turns to the other's", [sheet._player, sheet._drop_hint.visible], [other, false])
	var dropped: Array = []
	sheet.drop_requested.connect(func(id: String) -> void: dropped.append(id))
	await get_tree().process_frame
	await get_tree().process_frame
	sheet.hover(_center_of(sheet, "armor_plate"))
	var drop := InputEventAction.new()
	drop.action = "drop_item"
	drop.pressed = true
	sheet._input(drop)
	_check("... from which nothing can be dropped", dropped, [])
	press.call(shoulder.duplicate())
	_check("the shoulder turns back", sheet._player, me)
	await get_tree().process_frame
	var at := sheet._arrows[1].get_global_rect().get_center()
	_check("the arrows are on the screen, over the panel", [sheet.on_arrow(at), sheet.covers(at)], [true, true])
	Gamepad.click_on_sheet = true
	var attack := InputEventMouseButton.new()
	attack.button_index = MOUSE_BUTTON_LEFT
	Binds.set_event("sheet_test_attack", attack)
	_check("a click on an arrow is no shot", [Gamepad.taken("sheet_test_attack"), Gamepad.taken("jump")], [true, false])
	InputMap.erase_action("sheet_test_attack")
	Gamepad.click_on_sheet = false
	await _tab(hud)
	# Not by way of a disconnect: that pauses the world.
	_world.players.erase(2)
	Net.accepted_peers.erase(2)
	other.queue_free()
	Input.action_release("stat_sheet")
	remove_child(hud)
	hud.queue_free()


## One press of the sheet's key, whether it was down before or not.
func _tab(hud: Hud) -> void:
	for down: bool in [false, true, false]:
		if down:
			Input.action_press("stat_sheet")
		else:
			Input.action_release("stat_sheet")
		# A press counts for the whole frame it came in.
		await get_tree().process_frame
		await get_tree().process_frame
	hud._process(0.016)


func _center_of(sheet: StatSheet, item_id: String) -> Vector2:
	return (sheet._cells.find_key(item_id) as Control).get_global_rect().get_center()


## Everything the sheet tells on hover, buffs and debuffs as they come and go, and that its parts do not cover each
## other or the vitals and abilities of the HUD.
func _check_hover() -> void:
	var me: Player = _world.players[1]
	_world.set_character(me, "")
	for id: String in Content.items:
		if not Content.items[id].hidden:
			_world.give_item(me, id)
	_world.give_item(me, "armor_plate")
	me.reset_status()
	me.recompute_stats()
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	Input.action_press("stat_sheet")
	hud._process(0.016)
	for i in 3:
		await get_tree().process_frame
	var sheet := hud._sheet
	_check("no effects: nothing at the top", sheet._effects.visible, false)
	await _check_sheet_numbers(sheet, me)
	Effects.apply(_world, {"kind": "none"}, {"kind": "player", "id": 1}, "armor_break", -1.0, 1.0, 2)
	Barriers.add(_world, {"kind": "player", "id": 1}, 35.0)
	for id: String in Content.effects:
		Effects.apply(_world, {"kind": "none"}, {"kind": "player", "id": 1}, id)
	hud._process(0.016)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("a chip for each effect and the barrier", sheet._chips.size(), Content.effects.size() + 1)
	var break_tip := sheet._effect_tip(Effects.index_of("armor_break"))
	_check("a debuff with what it does", [break_tip.kind, "Броня: -12" in break_tip.about, "3 из 5" in break_tip.about], ["Дебаф", true, true])
	_check("the barrier is a buff", [sheet._effect_tip("any").kind, "35" in sheet._effect_tip("any").about], ["Баф", true])
	var armor := HoverTip.of_stat(Content.stats["armor"], me)
	_check("a stat names its sources", [Describe.label(Content.items.armor_plate.name_key, "") + " ×2" in armor.about,
		"Пробитая броня: -12" in armor.about], [true, true])
	var cell: Control = sheet._cells.find_key("armor_plate")
	sheet._items_scroll.ensure_control_visible(cell)
	await get_tree().process_frame
	var item := hud.tip_at(_center_of(sheet, "armor_plate"))
	_check("an item in full, with both copies", ["×2" in item.title, "Броня +8" in "\n".join(item.stats)], [true, true])
	_check("... and how to drop it", item.foot, "[G] выбросить")
	for entry: Control in sheet._tips:
		var tip: Dictionary = sheet._tips[entry].call()
		_check_text(tip)
	# These lie on what the heroes of a run strike, never on the heroes: the strip needs no room for them.
	for id: String in ["ghostly_magic", "ghostly_slow", "hex_mark", "sea_drag"]:
		me.effects.erase(Effects.index_of(id))
	hud._process(0.016)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := hud.get_viewport().get_visible_rect()
	var parts: Array[Control] = sheet._panels.duplicate()
	parts.append_array([hud._abilities, hud._own[0]])
	for i in parts.size():
		_check("part %d is on the screen" % i, screen.grow(1.0).encloses(parts[i].get_global_rect()), true)
		for j in i:
			_check("parts %d and %d stand apart" % [j, i], parts[i].get_global_rect().intersects(parts[j].get_global_rect()), false)
	_check("the strip gives way to the boss's health", await _strip_clears_boss(hud), true)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var frame := me._sample_input(0.016)
	_check("the hero runs on with the cursor free", [frame[2], (int(frame[5]) & NetConst.BTN_SPRINT) != 0], [-1.0, true])
	Input.action_release("move_forward")
	Input.action_release("sprint")
	me.effects.clear()
	me.clear_barriers()
	hud._last_life = -1.0  # no hit: this world has no enemies on screen to look for
	hud._process(0.016)
	_check("they are over: no chips, no tips", [sheet._chips.size(), sheet._effects.visible], [0, false])
	await _tab(hud)
	_check("closed: the HUD is whole again", hud._covered.all(func(c: Control) -> bool: return c.visible), true)
	remove_child(hud)
	hud.queue_free()


## Few numbers in large digits, only what has changed under them, and under each item what it gives.
func _check_sheet_numbers(sheet: StatSheet, me: Player) -> void:
	var health := "%s %s" % [Describe.number(me.stats["max_health"]), Describe.t("STAT_MAX_HEALTH_SHORT")]
	_check("the main stats stand out", _texts(sheet._headlines).size() >= 8 and health in " ".join(_texts(sheet._headlines)), true)
	var rows := _texts(sheet._stats)
	_check("under them what has changed", [Describe.t("STAT_ARMOR") in rows, Describe.t("STAT_SLIDE_DURATION_PCT") in rows,
		Describe.t("STAT_MAX_HEALTH") in rows, sheet._unchanged.visible], [true, false, false, true])
	_check("an item says what all its copies give", [(sheet._cells.find_key("armor_plate") as StatSheet.ItemCell).gain,
		(sheet._cells.find_key("nanobots") as StatSheet.ItemCell).gain], ["+8", "+1/с"])
	_check("no item of the base pack is without it", sheet._cells.keys().filter(func(c: StatSheet.ItemCell) -> bool:
		return c.gain == "" and Content.items[sheet._cells[c]].pack == "base"), [])
	var stats := me.stats.duplicate()
	me.stats["move_speed_pct"] = 77.0
	me.stats["control_resist"] = 33.0
	sheet.update(me)
	_check("numbers follow while it is open", ["+77%" in _texts(sheet._headlines), "33%" in _texts(sheet._stats)], [true, true])
	me.stats["move_speed_pct"] = 78.0
	var entry := sheet._headlines.get_child(0)
	sheet.update(me)
	_check("... without making the list anew", ["+78%" in _texts(sheet._headlines), sheet._headlines.get_child(0) == entry], [true, true])
	me.stats = stats
	sheet.update(me)
	await get_tree().process_frame
	await get_tree().process_frame
	var lists: Array = [sheet._headlines, sheet._stats, sheet._items]
	for list: Control in lists:
		var room := (list.get_parent() as Control).get_parent() if list == sheet._items else sheet._panels[0]
		_check("%s keeps inside its panel's width" % list.name, list.get_global_rect().end.x <= (room as Control).get_global_rect().end.x, true)
	var left := sheet._panels[0] as InkPanel
	var right := sheet._panels[1] as InkPanel
	_check("the text keeps off the leaning sides", [left.get_theme_constant("margin_right") - left.cut.y >= 20.0,
		right.get_theme_constant("margin_left") - right.cut.x >= 20.0], [true, true])
	var first_row := sheet._cells.keys().filter(func(c: Control) -> bool: return c.position.y == 0.0)
	_check("five items to a row, the scroll bar beside them", first_row.size(), 5)


func _texts(of: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	for l: Label in of.find_children("*", "Label", true, false):
		out.append(l.text)
	return out


func _strip_clears_boss(hud: Hud) -> bool:
	hud._boss_bar.visible = true
	await get_tree().process_frame
	hud._update_sheet(_world.local_player)
	await get_tree().process_frame
	var bar := hud._boss_bar.get_global_rect()
	var apart := hud._sheet._panels.all(func(c: Control) -> bool: return not c.get_global_rect().intersects(bar))
	hud._boss_bar.visible = false
	return apart


## No missing translation, number or placeholder in a tip.
func _check_text(tip: Dictionary) -> void:
	var text := "%s %s %s %s %s %s" % [tip.title, tip.get("kind", ""), tip.get("about", ""), "\n".join(tip.get("stats", [])),
		tip.get("lore", ""), tip.get("effects", []).map(func(e: Dictionary) -> String: return e.title + " " + e.text)]
	var bad := RegEx.create_from_string("(STAT|TIP|EFFECT|DAMAGE|ITEM|DESC)_[A-Z]|%[sd]|\\{").search(text)
	_check("the text of '%s'" % tip.title, bad.get_string() if bad else "", "")


## Abilities show their level; with the sheet open the cursor finds what the next one improves.
func _check_levels() -> void:
	var me: Player = _world.players[1]
	var spear: AbilityDef = Content.abilities["spear_throw"]
	_world.set_character(me, "")
	_world.give_item(me, "spear")
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	Input.action_press("stat_sheet")
	hud._process(0.016)
	for i in 3:
		await get_tree().process_frame
	_check("two copies are level 2 on the HUD", [hud._slots["spear_throw"]._level, hud._slots["dash"]._level], ["Ур. 2", "Ур. 1"])
	_check("the hero knows the sheet has the mouse", me.sheet_open, true)
	var tips: Array = hud._tips.values().map(func(t: Callable) -> Dictionary: return t.call())
	var titles: Array = tips.filter(func(t: Dictionary) -> bool: return t.has("level")).map(
		func(t: Dictionary) -> String: return "%s %d" % [t.title, t.level])
	titles.sort()
	_check("beside the open sheet the bar tells about every innate skill with its level", titles, ["Бег 1", "Бросок копья 2", "Призрачная молния 1", "Призрачная хватка 1",
		"Призрачность 1", "Призрачный прилив 1",
		"Прыжок 1", "Скольжение 1", "Стрейф 1"])
	var over := func(id: String) -> Dictionary: return hud.tip_at(hud._slots[id].get_global_rect().get_center())
	_check("over the strafe: further and sooner", Array(over.call("dash").get("upgrades", [])),
		["Дальность рывка: 5.4 м → 6.9 м (+1.5 м за уровень)", "Расход маны: 10 → 9 (-1 за уровень)",
		"Барьер после рывка: 0 → 5 (+5 за уровень)", "Скорость после рывка: 0% → 17.5% (+17.5% за уровень)"])
	var entry: Control = hud._sheet._headlines.get_child(0)
	_check("over an entry of the sheet: its tip", hud.tip_at(entry.get_global_rect().get_center()), hud._sheet._tips[entry].call())
	_check("over nothing: none", hud.tip_at(Vector2(2, 2)), {})
	var still := AbilityDef.new({"id": "screens_still"}, "core")
	for i in 3:
		hud._tip.point(HoverTip.of_ability(still, me.items), Rect2(5000, 5000, 10, 10))
		await get_tree().process_frame
	_check("no upgrades yet: the tip says so", hud._tip._lines.text, "Улучшения пока не заданы.")
	_check("the tip stays on the screen", hud.get_viewport().get_visible_rect().encloses(_tip_rect(hud._tip)), true)
	var own := spear.upgrades
	spear.upgrades = ItemDef.read_values({"damage": [50, 5], "stun": [1.0, 0.1, "UNIT_SECONDS"]})
	_check("upgrades show the numbers at this level and the next", Array(Describe.ability_upgrades(spear, me.items)),
		["Урон: 55 → 60 (+5 за уровень)", "stun: 1.1 с → 1.2 с (+0.1 с за уровень)"])
	_check("... the ones the ability reads", spear.upgrade("damage", 1000), 5045.0)
	spear.upgrades = own
	await _tab(hud)
	_check("closed: no tip, the mouse is the hero's", [hud._tip.visible, me.sheet_open], [false, false])
	remove_child(hud)
	hud.queue_free()


## The ability bar with what works by itself before the special, and its tips under the cursor of the held key.
func _check_cursor_key() -> void:
	var me: Player = _world.players[1]
	_world.set_character(me, "")
	_world.give_item(me, "armor_plate")
	me.reset_status()
	me.recompute_stats()
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	hud._process(0.016)
	for i in 3:
		await get_tree().process_frame
	_check("the bar: weapons, the strafe, passives, the special", hud._abilities.get_children(),
		[hud._slots["spear_throw"], hud._slots["hand_bolt"], hud._movement, hud._passives, hud._slots["ghost_grasp"]])
	_check("... all in one row", [hud._slots["ghost_grasp"].position.y, hud._movement.position.y],
		[hud._slots["spear_throw"].position.y, hud._slots["spear_throw"].position.y])
	hud.refresh_items()
	for i in 2:
		await get_tree().process_frame
	_check("... in the same order when made anew", hud._abilities.get_children(),
		[hud._slots["spear_throw"], hud._slots["hand_bolt"], hud._movement, hud._passives, hud._slots["ghost_grasp"]])
	_check_passive_bonus(hud, me)
	_check_effect_row(hud, me)
	hud._process(0.016)
	await get_tree().process_frame
	var vitals := hud._own[0].get_global_rect()
	_check("the health takes a quarter of the screen's width at most", vitals.size.x <= 288.0 and vitals.size.y <= 130.0, true)
	_check("... and stays on it", hud.get_viewport().get_visible_rect().encloses(vitals), true)
	_check("... with every inborn skill without a key", hud._passives.get_child_count(), 5)
	_check("... and it stands no taller for them", hud._passives.get_combined_minimum_size().y
		<= hud._slots["spear_throw"].get_combined_minimum_size().y + 1.0, true)
	_check("the cursor is the hero's", me.sheet_open, false)
	Input.action_press("show_cursor")
	hud._process(0.016)
	_check("the key frees the cursor without the sheet", [me.sheet_open, hud._sheet.visible, hud._minimap.modulate.a], [true, false, 1.0])
	var over := func(c: Control) -> Dictionary: return hud.tip_at(c.get_global_rect().get_center())
	for entry: Control in hud._tips:
		var tip: Dictionary = over.call(entry)
		_check("a tip over each part", tip.get("title", ""), hud._tips[entry].call().title)
		_check_text(tip)
	var grasp: Dictionary = over.call(hud._slots["ghost_grasp"])
	_check("the special names its debuffs", grasp.effects.map(func(e: Dictionary) -> String: return e.title), ["Схвачен", "Призрачность ×3"])
	_check("... and what they do", ["Физическая защита: -30% (-10% за заряд)" in grasp.effects[1].text, "Длится 20 с" in grasp.effects[1].text],
		[true, true])
	_check("... with its price", [grasp.cost, grasp.cooldown], [20.0, 20.0])
	_check("a weapon names what the passive adds to it", over.call(hud._slots["spear_throw"]).effects[0].title, "Призрачность")
	_check("the strafe hits nobody", over.call(hud._slots["dash"]).effects, [])
	await _check_tips_fit(hud)
	await _check_effect_tips(hud, me)
	hud.menu_open = true
	hud._process(0.016)
	_check("not under the in-game menu", [me.sheet_open, hud._tip.visible], [false, false])
	hud.menu_open = false
	Input.action_release("show_cursor")
	hud._process(0.016)
	_check("let go: the mouse is the hero's again", me.sheet_open, false)
	remove_child(hud)
	hud.queue_free()


func _tip_rect(tip: HoverTip) -> Rect2:
	return Rect2(tip.global_position, tip.size * tip.scale)


## Every tip of the bar is on the screen and off what it is about, also with a build that leaves every effect there is.
func _check_tips_fit(hud: Hud) -> void:
	var laden := ItemDef.new({"id": "screens_laden", "hidden": true})
	var many := AbilityDef.new({"id": "screens_tall"}, "core")
	many.upgrades = {}
	for i in 40:
		many.upgrades["line_%d" % i] = [1.0, 1.0, ""]
	for id: String in Content.effects:
		laden.hit_effects[id] = 2
	Content.items[laden.id] = laden
	var me := _world.local_player
	me.items[laden.id] = 1
	var bad: Array[String] = []
	var screen := hud.get_viewport().get_visible_rect()
	var tips: Array = hud._tips.keys().map(func(c: Control) -> Array: return [hud._tips[c].call(), c.get_global_rect(), false])
	var corner := Rect2(1100, 600, 40, 40)
	tips.append([HoverTip.of_ability(many, me.items), corner, false])
	tips.append([HoverTip.of_ability(many, me.items), corner, true])
	tips.append([HoverTip.of_ability(many, me.items), Rect2(10, 10, 40, 40), false])
	for t: Array in tips:
		hud._tip.point({}, Rect2())
		for i in 12:
			hud._tip.point(t[0], t[1], t[2])
			await get_tree().process_frame
		hud._tip.point(t[0], t[1], t[2])
		var r := _tip_rect(hud._tip)
		if not screen.encloses(r) or r.intersects(t[1]) or hud._tip.modulate.a < 1.0:
			bad.append("%s %s" % [t[0].title, r])
	_check("every tip is on the screen, beside its subject", bad, [] as Array[String])
	var spear: Array = HoverTip.of_ability(Content.abilities["spear_throw"], me.items).effects
	_check("a dozen effects: a few in full, the rest by name", [spear.size(), spear[-1].title], [HoverTip.FULL_EFFECTS + 1, "И ещё"])
	me.items.erase(laden.id)
	Content.items.erase(laden.id)


## The effects over the health, and the barrier, are told about like the abilities.
func _check_effect_tips(hud: Hud, me: Player) -> void:
	var broken := Effects.index_of("armor_break")
	me.effects[broken] = [2.5, 3, 1.0, 0]
	me.barrier[0] = 35.0
	for i in 3:
		hud._process(0.016)
		await get_tree().process_frame
	var tip := hud.tip_at(hud._effects.global_position + Vector2(10, 10))
	_check("an effect on the HUD: how much, how long, what it does", [tip.get("title"), tip.get("badge"), tip.get("time", [0.0])[0],
		"Броня: -12 (-4 за заряд)" in tip.get("about", "")], ["Пробитая броня", "×3", 2.5, true])
	_check_text(tip)
	var barrier := hud.tip_at(hud._barrier_label.get_global_rect().get_center())
	_check("the barrier too", [barrier.get("badge"), "35" in barrier.get("about", "")], ["35", true])
	me.effects.clear()
	me.clear_barriers()
	hud._last_life = -1.0  # no hit: this world has no enemies on screen to look for
	hud._process(0.016)
	_check("over: no tip", hud.tip_at(hud._effects.global_position + Vector2(10, 10)), {})


## Every passive tells its level; the one that follows the mana, what it gives now.
func _check_passive_bonus(hud: Hud, me: Player) -> void:
	var icons: Dictionary = {}
	for icon: HudWidgets.PassiveIcon in hud._passives.get_children():
		icons[icon._def.id] = icon
		_check("%s: its level" % icon._def.id, icon._level, "Ур. 1")
	var seen: Array[String] = []
	for share: float in [1.0, 0.46, 0.3, 0.1]:
		me.mana = me.stats["max_mana"] * share
		hud._process(0.016)
		seen.append(icons["ghost_tide"]._bonus)
	_check("the tide follows the mana", seen, ["+25%", "+6%", "0%", "-7%"])
	_check("the others have no number", icons["ghostliness"]._bonus, "")
	me.mana = me.stats["max_mana"]


## More effects than fit in a row go on in the next.
func _check_effect_row(hud: Hud, me: Player) -> void:
	hud._process(0.016)
	_check("no effects: no room taken", hud._effects.custom_minimum_size.y, 0.0)
	for e in 5:
		me.effects[e] = [2.1, 2, 1.0]
	hud._process(0.016)
	_check("five effects: two rows", hud._effects.custom_minimum_size.y, 2.0 * HudWidgets.EffectRow.STEP.y)
	me.effects.clear()


## A run that starts, or a server that goes away, takes the settings page with it: what was changed stays.
func _check_settings_saved() -> void:
	_remove(_path)
	Settings.load_file(_path)
	var screen := Control.new()
	add_child(screen)
	var page := SettingsMenu.new()
	screen.add_child(page)
	page._change("fov", 95.0)
	remove_child(screen)
	screen.queue_free()
	await get_tree().process_frame
	var cfg := ConfigFile.new()
	cfg.load(_path)
	_check("closed with the screen beneath: saved", cfg.get_value("screen", "fov", 0.0), 95.0)
	Settings.values = Settings.defaults()


## The lobby's run can start while its character selection is open: only a locked-in choice counts.
func _check_looked_at_character() -> void:
	var ids: Array = Content.characters.keys().filter(
		func(id: String) -> bool: return (Content.characters[id] as CharacterDef).selectable)
	for locked: bool in [false, true]:
		Net.args["character"] = ids[0]
		var screen := LobbyScreen.new()
		add_child(screen)
		screen.open_select()
		screen.select.pick(ids[1])
		if locked:
			screen.select.lock_in()
		remove_child(screen)
		screen.queue_free()
		await get_tree().process_frame
		_check("the run starts with the character %s" % ("locked in" if locked else "chosen before, not one looked at"),
			Net.args["character"], ids[1] if locked else ids[0])
	Net.args.erase("character")


## Numbers in the air when a match is left must not count against the next one.
func _check_damage_numbers() -> void:
	var before: int = Fx._numbers
	for i in 3:
		var match_root := Node3D.new()
		add_child(match_root)
		for k in Fx.MAX_NUMBERS:
			Fx.damage_number(match_root, Vector3.ZERO, 10.0, 0, false, "physical")
		remove_child(match_root)
		match_root.queue_free()
		await get_tree().process_frame
	_check("damage numbers left with a match are forgotten", Fx._numbers, before)


## The hints name the key the action is bound to.
func _check_key_hints() -> void:
	var me := _world.local_player
	_check("the default key", _hints(me), ["E", "E", "P"])
	Binds.set_event("interact", _key(KEY_T))
	Binds.set_event("pause", _key(KEY_O))
	_check("a rebound key", _hints(me), ["T", "T", "O"])
	InputSetup.reset()


## The menu pauses and goes on; over the game a pause is only a word at the timer.
func _check_pause() -> void:
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	var menu := GameMenu.new()
	menu.world = _world
	add_child(menu)
	var state := func() -> Array:
		hud._process(0.016)
		menu._process(0.016)
		return [menu._pause.text, menu._note.text, hud._difficulty_label.text == "ПАУЗА", hud._center_band.visible]
	_check("the menu has a pause", [menu._pause.visible, state.call()[0], state.call()[2]], [true, "ПАУЗА", false])
	_world.paused = true
	_world.pause_by = "Me"
	_check("paused: it can be ended, no band across the screen", state.call(), ["СНЯТЬ ПАУЗУ", "Пауза: Me", true, false])
	_world.pause_disconnect = true
	_check("... who was lost", state.call()[1], "Пауза: Me отключился")
	_world.pause_disconnect = false
	_world.resume_in = 2.5
	_check("the end of it is counted", state.call(), ["ПАУЗА", "Продолжаем через 3 (Me)", true, true])
	_world.resume_in = 0.0
	_world.paused = false
	_check("over: nothing is left of it", state.call().slice(2), [false, false])
	_world.run_over = true
	menu._process(0.016)
	_check("a finished run has no pause", menu._pause.visible, false)
	_world.run_over = false
	for c: Node in [hud, menu]:
		remove_child(c)
		c.queue_free()


## The keys named by: the hint at a map object, at the boss point, in the in-game menu.
func _hints(me: Player) -> Array:
	var object: Dictionary = _world.objects.list.values()[0]
	me.position = object.pos
	var out: Array = [_keys_in(InteractHint.text(_world, me))]
	var view := BossView.new()
	view.world = _world
	me.position = view.point()
	out.append(_keys_in(view.prompt(me)))
	view.free()
	var menu := GameMenu.new()
	add_child(menu)
	var note: Array = menu.find_children("*", "Label", true, false).filter(
		func(l: Label) -> bool: return l.text.contains("Пауза для всех"))
	out.append((note[0] as Label).text.get_slice("—", 1).strip_edges().trim_suffix(".") if not note.is_empty() else "")
	remove_child(menu)
	menu.queue_free()
	return out


## "[E] ПОДОБРАТЬ" -> "E".
func _keys_in(text: String) -> String:
	return text.get_slice("[", 1).get_slice("]", 0) if "[" in text else ""


## A .pck mod's png icon is not imported: it is read from the file itself.
func _check_packed_icon() -> void:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var png := "user://screens_test_%d.png" % OS.get_process_id()
	var pack := "user://screens_test_%d.pck" % OS.get_process_id()
	image.save_png(png)
	var packer := PCKPacker.new()
	packer.pck_start(pack)
	packer.add_file("res://mods/screens_test/icons/shard.png", ProjectSettings.globalize_path(png))
	packer.flush()
	ProjectSettings.load_resource_pack(pack)
	var tex := HudStyle.icon("screens_test", "shard")
	_check("a packed mod's png icon shows", tex != null and tex.get_width() == 8, true)
	_remove(png)
	_remove(pack)


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


## With everything picked up and many abilities (a mod may add any number) the rows wrap, clear of the rest.
func _check_full_bars() -> void:
	var me: Player = _world.players[1]
	for id: String in Content.items:
		if not Content.items[id].hidden:
			_world.give_item(me, id)
	for i in 12:
		var def := AbilityDef.new()
		def.id = "screens_%d" % i
		def.mod_id = "core"
		Content.abilities[def.id] = def
		me.ability_state[def.id] = [1, 0.0, 1]
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	hud._boss_bar.visible = true
	for i in 4:
		await get_tree().process_frame
	var view := hud.get_viewport().get_visible_rect()
	var items := hud._items_box.get_global_rect()
	var abilities := hud._abilities.get_global_rect()
	_check("a full item bar stays clear of the boss's health", items.intersects(hud._boss_bar.get_global_rect()), false)
	_check("many abilities stay on screen", view.encloses(abilities), true)
	_check("... clear of the health", abilities.intersects(hud._own[0].get_global_rect()), false)
	remove_child(hud)
	hud.queue_free()


## Mods run their own code: the player is told to install only trusted ones, where they manage them and
## before anything is downloaded.
func _check_mod_warning() -> void:
	var menu := ModsMenu.new()
	add_child(menu)
	_check("the mods menu warns", _says(menu, "доверенных источников"), true)
	var plan := {"missing": [], "enable": [], "disable": [],
		"download": [{"id": "shock", "version": "1.0.0", "repo": "someone/shock@v1.0.0"}]}
	var join := JoinModsDialog.new()
	join.plan = plan
	add_child(join)
	_check("so does a download from a server's list", _says(join, "доверенных источников"), true)
	plan.download = []
	plan.enable = ["shock"]
	var enable := JoinModsDialog.new()
	enable.plan = plan
	add_child(enable)
	_check("... not needed for mods already installed", _says(enable, "доверенных источников"), false)
	for dialog: Node in [menu, join, enable]:
		dialog.queue_free()
	await get_tree().process_frame


func _says(node: Node, text: String) -> bool:
	return node.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return text in l.text)


## Nor is its .glb model: read from the file, it keeps the surfaces the game gives its materials to.
func _check_packed_model() -> void:
	var pack := "user://screens_test_model_%d.pck" % OS.get_process_id()
	var packer := PCKPacker.new()
	packer.pck_start(pack)
	packer.add_file("res://mods/screens_test/models/box.glb", ProjectSettings.globalize_path("res://mods/core/models/crate.glb"))
	packer.flush()
	ProjectSettings.load_resource_pack(pack)
	var imported := Models.mesh("res://mods/core/models/crate.glb")
	var packed := Models.mesh("res://mods/screens_test/models/box.glb")
	_check("packed mod's glb model loads", packed != null, true)
	if packed:
		_check("... with the surfaces of the imported one", _surfaces(packed), _surfaces(imported))
		_check("... of the same size", packed.get_aabb().is_equal_approx(imported.get_aabb()), true)
		var body := StandardMaterial3D.new()
		var mi := Models.instance("res://mods/screens_test/models/box.glb", body, body)
		_check("... taking the game's materials", mi.get_surface_override_material(0), body)
		mi.free()
	_remove(pack)


func _surfaces(m: Mesh) -> Array:
	var out: Array = []
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i)
		out.append(mat.resource_name if mat else "")
	out.sort()
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
