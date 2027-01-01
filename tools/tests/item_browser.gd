extends Node
## The pack of inborn abilities and the item browser: what is in the pack and where it shows, that nobody finds
## its cards, the browser's packs, cards and details, items never found shown in full, and its layout at several
## window sizes. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/item_browser.gd

const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1536, 648), Vector2i(1152, 864)]
## The packs chests draw from, in the order of the browser.
const FOUND_PACKS := ["base", "harvest", "brink", "arsenal", "requiem", "bastion", "relics", "vows", "chancery", "sideshow", "clockwork"]
const INBORN := ["skill_sprint", "skill_jump", "skill_slide", "skill_dash", "spear", "ghost_hand", "ghost_grasp", "ghost_tide", "ghostliness",
	"toll_blade", "toll_chain", "toll_run", "toll_debt", "toll_levy", "toll_duel", "hex_guns", "hex_rail", "hex_mortar", "hex_leap", "surface_grip", "hot_swap", "hex_overrun",
	"ruda_fire", "ruda_beam", "ruda_levitation", "ruda_defilement", "ruda_hoard", "ruda_field", "ruda_sea"]

var _failed := 0


func _ready() -> void:
	# The keys that the tips of abilities tell are kept in the settings.
	Net.args["settings"] = "user://item_browser.cfg"
	Settings.load_file()
	TranslationServer.set_locale("ru")
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	_run()


func _run() -> void:
	_check_pack()
	_check_power()
	_check_sheet()
	await _check_browser()
	await _check_mod_pack()
	print("[test] item_browser: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_pack() -> void:
	var items := ItemBrowser.items_of("innate")
	_check("the inborn abilities", items.map(func(d: ItemDef) -> String: return d.id), INBORN)
	_check("the pack's name", Content.pack_name(items[0]), "Врождённые способности")
	for def: ItemDef in items:
		var wrong: Array = []
		if def.rarity != "innate":
			wrong.append("rarity")
		if def.chest_allowed or def.enemy_allowed or not def.hidden:
			wrong.append("can be found")
		if Describe.t(def.name_key) == def.name_key or Describe.t(def.lore_key) == def.lore_key:
			wrong.append("text")
		if HudStyle.icon(def.mod_id, def.id) == null:
			wrong.append("icon")
		var text := Describe.item(def, 1)
		if "{" in text:
			wrong.append("a number is missing: " + text)
		if ItemBrowser.sources(def).size() != 1:
			wrong.append("sources")
		_check(def.id, wrong, [])
	for id: String in Content.characters:
		if not (Content.characters[id] as CharacterDef).selectable:
			continue
		for item_id: String in Content.characters[id].items:
			_check("%s's %s is in the pack" % [id, item_id], Content.items[item_id].pack, "innate")
	_check("the sprint says how fast", "50%" in Describe.item(Content.items.skill_sprint, 1), true)
	_check("the strafe says how far", "5.4 м" in Describe.item(Content.items.skill_dash, 1), true)
	_check("chests never draw the pack", ItemBrowser.chance("innate"), 0.0)
	_check("the other packs have the same chance", FOUND_PACKS.filter(
		func(id: String) -> bool: return not is_equal_approx(ItemBrowser.chance(id), 100.0 / FOUND_PACKS.size())), [])
	_check("every pack has a picture", Content.packs.values().filter(func(d: PackDef) -> bool:
		return HudStyle.icon(d.mod_id, "pack_" + d.id) == null).map(func(d: PackDef) -> String: return d.id), [])
	_check("every card to be found has one", Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack != "" and HudStyle.icon(d.mod_id, d.id) == null).map(func(d: ItemDef) -> String: return d.id), [])
	_check("who has the spear", ItemBrowser.sources(Content.items.spear), PackedStringArray(["С начала забега есть у персонажей: Navij."]))
	_check("a character nobody can pick is not named", ItemBrowser.sources(Content.items.bow), PackedStringArray())
	_check("every rarity has a name", Content.rarities.keys().filter(
		func(id: String) -> bool: return Content.rarity_name(id) == id), [])


## Power: what each card says it is worth, and what the heroes come to at the start (docs/balance-units.md, 8).
func _check_power() -> void:
	_check("every card and inborn ability says its power", Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack != "" and d.variant_of == "" and d.power <= 0.0).map(func(d: ItemDef) -> String: return d.id), [])
	for hero: Array in [["navij", "64.9"], ["ruda", "66.5"], ["hex", "68.8"], ["toll", "54.5"]]:
		var items := Content.innate_items(hero[0])
		items.merge(Content.character(hero[0]).items)
		_check("%s's power at the start" % hero[0], "%.1f" % Power.of_build(hero[0], items), hero[1])
	_check("a card counts by its copies", "%.1f" % Power.of_item(Content.items.armor_plate, 3), "3.0")
	_check("an inborn one by its level", "%.1f" % Power.of_item(Content.items.spear, 3), "17.2")
	_check("... none past the end of every number", "%.1f" % Power.of_item(Content.items.skill_jump, 1000), "10.3")
	_check("... and nothing for one of no use to him", Power.of_item(Content.items.skill_jump, 1, "ruda"), 0.0)
	_check("an ability counts as what gives it", "%.1f" % Power.of_ability("spear_throw", {"spear": 1}), "16.2")
	_check_boosts()


## What the found cards add to each ability, and which of them are named for it.
func _check_boosts() -> void:
	var held := {"spear": 1, "ghost_hand": 1, "skill_dash": 1, "skill_jump": 1, "skill_sprint": 1, "power_cell": 2,
		"reflex_booster": 1, "heat_sink": 1, "tall_boots": 1, "armor_plate": 4, "ember_round": 1, "salvo_rack": 1,
		"tripwire": 1, "loyal_drone": 1, "oath_banner": 1, "echo_coil": 1}
	var told := func(id: String) -> Dictionary:
		var out := {}
		for boost: Array in Power.boosts(Content.items[id], held):
			out[boost[0].id] = "%.1f" % boost[2]
		return out
	_check("a thrown weapon: damage by its copies, attack speed, hits, both halves of the banner, no echo", told.call("spear"),
		{"oath_banner": "6.0", "echo_coil": "5.5", "power_cell": "2.0", "ember_round": "1.1", "reflex_booster": "1.0"})
	_check("a spell: cooldown and what a spell sets off, half of the banner", told.call("ghost_hand"),
		{"echo_coil": "17.9", "oath_banner": "3.0", "salvo_rack": "3.0", "power_cell": "2.0", "ember_round": "1.1", "heat_sink": "1.0"})
	_check("a dash that deals no damage", told.call("skill_dash"), {"heat_sink": "1.0", "tripwire": "0.9"})
	_check("a jump and a sprint share the boots", [told.call("skill_jump"), told.call("skill_sprint")],
		[{"tall_boots": "0.5"}, {"tall_boots": "0.5"}])
	_check("more charges are all for the ability they name", [Power.boosts(Content.items.hex_leap, {"hex_second_leap": 1})[0][2],
		Power.boosts(Content.items.leap_bomb, {"hex_second_leap": 1})[0][2], Power.boosts(Content.items.hex_rail, {"hex_second_leap": 1})],
		[4.5, 4.5, []])
	_check("the strongest first", Power.boosts(Content.items.spear, held)[0][0].id, "oath_banner")
	_check("an ability is worth itself and all that", "%.1f" % Power.of_ability("spear_throw", held), "31.8")
	_check("... which its tip says, with the items by name", [HoverTip.of_ability(Content.abilities.spear_throw, held).kind.get_slice("\n", 1),
		Describe.plain(HoverTip.of_ability(Content.abilities.spear_throw, held).boosts)],
		["Сила: 31.8 (своя 16.2, от предметов 15.6)", ", ".join(Power.boosts(Content.items.spear, held).map(func(b: Array) -> String:
			return Describe.t(b[0].name_key) + (" ×2" if b[1] == 2 else "") + " +" + Describe.power(b[2])))])
	var many := {"power_cell": 1, "targeting_module": 1, "reflex_booster": 1, "ember_round": 1, "venom_gland": 1}
	_check("one too many is named all the same", Describe.boosts_line(Content.items.spear, many, 4).count("[color"), 5)
	_check("... two are summed", Describe.boosts_line(Content.items.spear, many, 3).ends_with(Describe.t("TIP_BOOSTS_REST") % [2, "1.9"]), true)
	_check("without them it says its own alone", [HoverTip.of_ability(Content.abilities.spear_throw, {"spear": 1}).kind.get_slice("\n", 1),
		HoverTip.of_ability(Content.abilities.spear_throw, {"spear": 1}).boosts], ["Сила: 16.2", ""])
	_check("a passive too", HoverTip.of_skill(Content.items.skill_jump, 1, {}, "navij", held).kind.get_slice("\n", 1),
		"Сила: 1.8 (своя 1.3, от предметов 0.5)")
	_check("... none for a hero it is of no use to", HoverTip.of_skill(Content.items.skill_jump, 1, {}, "ruda", held).kind, Describe.t("TIP_PASSIVE"))
	var over: Array = []
	var known := ["damage", "attack", "shot", "cooldown", "cast", "movement", "primary", "mana", "paid", "jump", "speed"]
	for item: ItemDef in Content.items.values():
		for def: ItemDef in Content.items.values():
			if def.levels:
				for boost: Array in Power.boosts(def, {item.id: 1}):
					if boost[2] > Power.of_def(item) + 0.01:
						over.append([item.id, def.id])
		if item.boosts != null:
			for kind: String in item.boosts:
				if kind not in known and not Content.items.has(kind):
					over.append([item.id, kind])
	_check("no card adds more than it is worth, or to what there is not", over, [])


func _check_sheet() -> void:
	var p := Player.new()
	p.items = Content.innate_items()
	p.items.merge(Content.character("archer").items)
	p.items["armor_plate"] = 2
	p.stats = StatBlock.compute({}, p.items)
	var sheet := StatSheet.new()
	add_child(sheet)
	sheet.refresh(p)
	_check("the sheet lists what was found, not what the character came with", [sheet._shown, sheet._count.text], [["armor_plate"], "2"])
	remove_child(sheet)
	sheet.queue_free()
	p.free()


func _check_browser() -> void:
	Profile.data = Profile.empty()
	Profile.data.items_found = ["armor_plate", "fate_core"]
	var layer := CanvasLayer.new()
	add_child(layer)
	var menu := GameMenu.new()
	layer.add_child(menu)
	var seen: Array = []
	var note := func(ctx: Dictionary) -> void: seen.append([ctx.item.id, ctx.known])
	Hooks.on("items.page", note)
	var page := menu.open_items()
	await _frames(2)
	_check("a card for each pack", page._pack_cards.keys(), ["base", "innate"] + FOUND_PACKS.slice(1))
	var drawn: Array = page._pack_cards.values()
	_check("... whose name stays clear of the picture", drawn.filter(func(c: Control) -> bool:
		var title: Label = c.find_children("*", "Label", true, false)[0]
		return title.get_global_rect().position.y < (c.get_node("Picture") as Control).get_global_rect().end.y - 4.0).map(
			func(c: Control) -> String: return c.pack.id), [])
	_check("... with its picture", drawn.filter(func(c: Node) -> bool: return not c.has_node("Picture")), [])
	_check("the first pack is open", [page._pack, page._item_cards.size()], ["base", 23])
	var first: String = page._item_cards.keys()[0]
	_check("... on its first item", page._item, first)
	_check("mods hear of it", seen, [[first, true]])
	_check("no item is a silhouette", _silhouettes(page), 0)
	page.show_item("armor_plate")
	_check("the item is described", _says(page._details, "Броня +4"), true)
	page.show_item("fate_core")
	_check("one never found is too", [_says(page._details, Describe.t("ITEM_FATE_CORE_NAME").to_upper()),
		seen.back()], [true, ["fate_core", true]])
	(page._pack_cards.innate as Button).pressed.emit()
	_check("a click opens the other pack", [page._pack, page._item_cards.size()], ["innate", INBORN.size()])
	for size in SIZES:
		get_window().size = size
		get_window().content_scale_size = Vector2i.ZERO
		for id: String in page._pack_cards:
			page.show_pack(id)
			for item: String in [page._item, page._item_cards.keys().back()]:
				page.show_item(item)
				await _frames(3)
				_check("%s, %s at %s" % [id, item, size], _layout_faults(page), [])
	page.buttons.get_child(0).pressed.emit()
	await _frames(2)
	_check("Back closes it", is_instance_valid(page), false)
	layer.queue_free()
	await _frames(1)


## A pack of a mod shows up by itself, also one whose names are long and whose items have no icons.
func _check_mod_pack() -> void:
	var info := ModInfo.new()
	info.id = "testmod"
	var api := ModApi.new(info)
	api.pack({"id": "test_pack", "weight": 25.0})
	api.pack({"id": "test_empty", "weight": 0.0})
	api.item({"id": "test_a_very_long_name_without_a_text", "pack": "test_pack", "rarity": "red"})
	var page := ItemBrowser.new()
	add_child(page)
	_check("a mod's pack is there, an empty one is not", page._pack_cards.keys(),
		["base", "innate"] + FOUND_PACKS.slice(1) + ["test_pack"])
	_check("... a hand of its cards in place of a picture", page._pack_cards.test_pack.has_node("Picture"), false)
	page.show_pack("test_pack")
	await _frames(3)
	_check("... and fits", _layout_faults(page), [])
	_check("its chance, a quarter of the base pack's", is_equal_approx(ItemBrowser.chance("test_pack") * 4.0, ItemBrowser.chance("base")), true)
	page.queue_free()


## Columns off the screen or over each other, and controls that stick out of their column sideways.
func _layout_faults(page: ItemBrowser) -> Array:
	var out: Array = []
	var screen := page.get_viewport_rect().grow(0.5)
	var columns := page.body.get_node("Columns").get_children()
	for i in columns.size():
		var column := columns[i] as ScrollContainer
		var r := column.get_global_rect()
		if not screen.encloses(r) or r.size.y < 300.0:
			out.append("%s at %s" % [column.name, r])
		if i > 0 and r.intersects((columns[i - 1] as Control).get_global_rect()):
			out.append("%s over its neighbour" % column.name)
		for c: Control in column.get_child(0).find_children("*", "Control", true, false):
			var at := c.get_global_rect()
			if at.position.x < r.position.x - 0.5 or at.end.x > r.end.x + 0.5:
				out.append("%s sticks out of %s: %s" % [c.get_class(), column.name, at])
	if not screen.encloses(page.buttons.get_global_rect()):
		out.append("buttons")
	return out


func _silhouettes(node: Node) -> int:
	return node.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is ProfileScreen.Silhouette).size()


func _says(node: Node, text: String) -> bool:
	for c: Node in node.find_children("*", "Control", true, false):
		if (c is Label and text in c.text) or (c is RichTextLabel and text in c.text):
			return true
	return false


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
