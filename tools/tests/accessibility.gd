extends Node
## Accessibility: every screen fits (or scrolls) at 150% of the interface and at 150% of the texts, what colour
## tells has another cue, subtitles, the calm switch, hold or toggle, mono, crosshair, outlines, presets. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/accessibility.gd

var _layer: CanvasLayer
var _world: World
var _frame := 0
var _failed := 0
var _path := "user://accessibility_test_%d.cfg" % OS.get_process_id()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file(_path)
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	TextScale.ensure_added(self)
	TestPad.plug()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frame += 1
	if _frame == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	var window := get_window().size
	for size: Array in [[Vector2i(1280, 720), 1.5, 1.0], [Vector2i(1280, 720), 1.0, 1.5], [Vector2i(1280, 720), 1.5, 1.5]]:
		get_window().size = size[0]
		Settings.set_value("ui_scale", size[1])
		Settings.set_value("text_scale", size[2])
		await _frames(3)
		await _check_layouts("interface %d%%, texts %d%%" % [size[1] * 100, size[2] * 100])
	Settings.set_value("ui_scale", 1.0)
	Settings.set_value("text_scale", 1.0)
	get_window().size = window
	await _frames(2)
	await _check_colors()
	await _check_captions()
	await _check_calm()
	await _check_held()
	await _check_sight()
	await _check_presets()
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	print("[test] accessibility: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- Colour ----------------------------------------------------------------------

func _check_colors() -> void:
	var rarities := ["white", "green", "epic", "red", "yellow"]
	var marks := {}
	for id: String in rarities:
		marks[Content.rarity_mark(id)] = true
	_check("every rarity has a shape of its own", marks.size(), rarities.size())
	var plain := rarities.map(Content.rarity_color)
	var danger := Palette.DANGER
	Settings.set_value("colorblind", Access.DEUTAN)
	_check("another palette for red-green blindness", [Content.rarity_color("green") != plain[1],
		Content.rarity_color("red") != plain[3], Content.rarity_color("white") == plain[0]], [true, true, true])
	_check("... where epic stays apart from the others", [Content.rarity_color("epic") != plain[2],
		rarities.filter(func(id: String) -> bool:
			return id != "epic" and _apart(Content.rarity_color(id), Content.rarity_color("epic")) < 0.25)], [true, []])
	_check("... and danger turns orange", [Palette.DANGER, UiStyle.blood], [Access.DANGER_CHOICES[0], Access.DANGER_CHOICES[0]])
	Settings.set_value("colorblind", Access.TRITAN)
	_check("another for blue-yellow blindness", Content.rarity_color("yellow") != plain[4], true)
	_check("... where red stays", Palette.DANGER, danger)
	for kind in 4:
		Settings.set_value("colorblind", kind)
		var colors := {}
		for i in 8:
			colors[Access.player_color(i).to_html()] = true
		_check("eight players, eight colours (%d)" % kind, colors.size(), 8)
	Settings.set_value("colorblind", Access.NONE)
	Settings.set_value("danger_color", 3)
	_check("the danger colour can be chosen", [Palette.DANGER, UiStyle.blood], [Access.DANGER_CHOICES[2], Access.DANGER_CHOICES[2]])
	Settings.set_value("danger_color", 0)
	_check("... and put back", [Palette.DANGER, UiStyle.blood], [danger, Ink.BLOOD])
	var def: ItemDef = Content.items["armor_plate"]
	var icon := HudWidgets.ItemIcon.new(def, 1)
	_check("an item's icon carries its rarity's shape", icon.mark, Content.rarity_mark(def.rarity))
	icon.free()


## How far apart two colours are, very roughly: by their channels.
func _apart(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


# --- Subtitles -------------------------------------------------------------------

func _check_captions() -> void:
	var me: Player = _world.players[1]
	_world.local_player = me
	me.yaw = 0.0
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	await _frames(2)
	var captions: Captions = hud.part("captions").control
	var ahead := PlayerMotor.aim_dir(0.0, 0.0)
	var right := ahead.cross(Vector3.UP)
	Sfx.play_at("boss_roar", me.position + ahead * 10.0)
	_check("off, nothing is written", captions.texts().size(), 0)
	Settings.set_value("subtitles", true)
	Sfx.play_at("spider_attack", me.position - ahead * 6.0)
	Sfx.play_at("spider_attack", me.position - ahead * 7.0)
	Sfx.play_at("golem_throw", me.position - right * 45.0)
	Sfx.play_at("spider_attack", me.position + right * 60.0)
	Sfx.play("evacuation_alarm")
	Sfx.play_at("step", me.position)
	_check("what is heard and from where, one line for a crowd", Array(captions.texts()), [
		tr("CAPTION_FROM") % [tr("CAPTION_CREATURE"), tr("CAPTION_BEHIND")],
		tr("CAPTION_FROM") % [tr("CAPTION_GOLEM_THROW"), tr("CAPTION_FAR") % tr("CAPTION_LEFT")],
		tr("CAPTION_EVACUATION_ALARM")])
	_check("ahead and to the right", [Captions.direction(ahead * 10.0, 0.0), Captions.direction(right * 10.0, 0.0)],
		[tr("CAPTION_AHEAD"), tr("CAPTION_RIGHT")])
	var calm := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("caption.show", calm)
	Sfx.play("orbital_strike")
	Hooks.off("caption.show", calm)
	_check("a mod can stop one", captions.texts().size(), 3)
	captions._process(Captions.STAYS + 0.1)
	_check("they leave", captions.texts().size(), 0)
	Settings.set_value("subtitles", false)
	var bare: Array = Content.sounds.values().filter(func(d: SoundDef) -> bool:
		return d.subtitle != "" and tr(d.subtitle) == d.subtitle)
	_check("every subtitle has its words", bare.map(func(d: SoundDef) -> String: return d.id), [])
	hud.queue_free()
	await _frames(2)


# --- Flashes and motion ----------------------------------------------------------

func _check_calm() -> void:
	Settings.set_value("camera_shake", true)
	Settings.set_value("flashes", true)
	_check("lights flash whole", Access.flash(), 1.0)
	Settings.set_value("calm", true)
	_check("one switch stops flashes, shake, distortions and the motion of menus", [Access.flash(),
		Settings.values.flashes, Settings.values.camera_shake, Settings.values.hit_flash,
		Settings.values.distortions, Settings.values.menu_motion], [Access.FAINT, false, false, false, false, false])
	Settings.set_value("flashes", true)
	_check("... and holds them off", Settings.values.flashes, false)
	var stage := MenuStage.new()
	add_child(stage)
	await _frames(2)
	stage.zoom(2.0)
	stage.turn(100.0)
	stage.release()
	var facing := stage.camera.position
	await _frames(1)
	var there := stage.camera.position
	await _frames(3)
	_check("the menu's camera is there at once and stays", [there.distance_to(facing) > 0.1,
		stage.camera.position.is_equal_approx(there)], [true, true])
	stage.queue_free()
	Settings.set_value("calm", false)
	_check("off again, what was set before comes back", [Settings.values.camera_shake, Settings.values.flashes,
		Settings.values.menu_motion], [true, true, true])


# --- Hold or switch --------------------------------------------------------------

func _check_held() -> void:
	var held := HeldInput.new()
	var down := []
	Input.action_press("crouch")
	await get_tree().physics_frame
	down.append(held.down("crouch", true))
	Input.action_release("crouch")
	await get_tree().physics_frame
	await get_tree().physics_frame
	down.append(held.down("crouch", true))
	Input.action_press("crouch")
	await get_tree().physics_frame
	down.append(held.down("crouch", true))
	Input.action_release("crouch")
	_check("a press switches on, the next one off", down, [true, true, false])
	held.drop()
	Input.action_press("sprint")
	await get_tree().physics_frame
	var now := held.down("sprint", false)
	Input.action_release("sprint")
	await get_tree().physics_frame
	_check("held, it is down only while pressed", [now, held.down("sprint", false)], [true, false])
	var both := func() -> Array:
		var on := []
		for i in AudioServer.get_bus_effect_count(0):
			if AudioServer.get_bus_effect(0, i) is AudioEffectStereoEnhance:
				on.append([AudioServer.get_bus_effect(0, i).pan_pullout, AudioServer.is_bus_effect_enabled(0, i)])
		return on
	Settings.set_value("mono", true)
	_check("mono folds both ears into one", both.call(), [[0.0, true]])
	Settings.set_value("mono", false)
	_check("... and lets go", both.call(), [[0.0, false]])


# --- Crosshair and outlines ------------------------------------------------------

func _check_sight() -> void:
	var cross := Control.new()
	cross.draw.connect(Hud.draw_crosshair.bind(cross))
	add_child(cross)
	Settings.set_value("crosshair_size", 2.0)
	Settings.set_value("crosshair_color", 2)
	Settings.set_value("crosshair_outline", 0.0)
	cross.queue_redraw()
	await _frames(2)
	_check("the crosshair takes the chosen colour", Access.crosshair_color(UiStyle.bone), Access.CROSSHAIR_CHOICES[1])
	cross.queue_free()
	Settings.set_value("crosshair_size", 1.0)
	Settings.set_value("crosshair_color", 0)
	Settings.set_value("crosshair_outline", 1.0)

	var view := EnemyView.new()
	_world.add_child(view)
	view.setup(true, _world.level)
	await _frames(1)
	var outlines: bool = Settings.values.outlines
	Settings.values.outlines = false
	view.apply_graphics()
	var overlays := func() -> Array:
		return view.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D and n.material_overlay != null)
	_check("no outlines asked for, none drawn", overlays.call().size(), 0)
	Settings.set_value("enemy_outline", true)
	await _frames(2)
	var lit: Array = overlays.call()
	_check("enemies are outlined in the danger colour", not lit.is_empty() and lit.all(func(n: MultiMeshInstance3D) -> bool:
		return (n.material_overlay as ShaderMaterial).get_shader_parameter("color") in [Palette.DANGER, null]), true)
	Settings.set_value("enemy_outline", false)
	await _frames(2)
	_check("... and not any more", overlays.call().size(), 0)
	Settings.values.outlines = outlines
	view.queue_free()

	var drop := PickupView.new()
	_world.add_child(drop)
	drop.setup(_world, Content.items["armor_plate"])
	Settings.set_value("pickup_outline", true)
	await _frames(2)
	var rings := func() -> int:
		return drop.get_children().filter(func(n: Node) -> bool:
			return n is MeshInstance3D and n.mesh == PickupView._ring_mesh and not n.is_queued_for_deletion()).size()
	_check("an item on the ground gets its ring", rings.call(), 1)
	Settings.set_value("pickup_outline", false)
	await _frames(2)
	_check("... and loses it", rings.call(), 0)
	drop.queue_free()


# --- Presets and the first start -------------------------------------------------

func _check_presets() -> void:
	Settings.offered = false
	_check("offered at the first start", AccessOffer.due(), true)
	var offer := AccessOffer.new()
	add_child(offer)
	await _frames(2)
	var switches := func() -> Array:
		return offer.body.find_children("preset_*", "CheckButton", true, false)
	_check("a switch for every preset", switches.call().size(), Access.presets().size())
	for preset: String in Access.presets():
		var before := {}
		for setting: String in Access.presets()[preset].values:
			if not Settings.SCHEMA.has(setting):
				before[setting] = "unknown setting"
		_check("%s sets only what there is" % preset, before, {})
		_check("%s has its words" % preset, tr(Access.presets()[preset].name_key) != Access.presets()[preset].name_key, true)
	var large: CheckButton = offer.body.find_child("preset_large", true, false)
	large.grab_focus()
	large.button_pressed = true
	await _frames(2)
	_check("a preset sets its values", [Settings.values.ui_scale, Settings.values.text_scale, Access.preset_on("large")],
		[1.25, 1.25, true])
	var sliders := offer.body.find_children("*", "HSlider", true, false)
	_check("... the sizes show it", sliders.map(func(s: HSlider) -> float: return s.value), [1.25, 1.25])
	var focus := get_viewport().gui_get_focus_owner()
	_check("... and the focus stays on it", String(focus.name) if focus else "", "preset_large")
	(offer.body.find_child("preset_large", true, false) as CheckButton).button_pressed = false
	await _frames(2)
	_check("off, the defaults are back", [Settings.values.ui_scale, Settings.values.text_scale], [1.0, 1.0])
	Content.access_presets["test"] = {"name_key": "PRESET_CALM", "values": {"mono": true}}
	Access.set_preset("test", true)
	_check("a mod's preset works the same", [Settings.values.mono, Access.preset_on("test")], [true, true])
	Access.set_preset("test", false)
	Content.access_presets.erase("test")
	var closed := [false]
	offer.closed.connect(func() -> void: closed[0] = true)
	offer.pad_back()
	await _frames(2)
	_check("B closes it, and it does not come again", [closed[0], Settings.offered, AccessOffer.due()], [true, true, false])
	Settings.load_file(Settings.path)
	_check("... also after a restart", Settings.offered, true)

	var page := SettingsMenu.new()
	add_child(page)
	await _frames(2)
	# "Less flashing and motion" is a setting of the section itself: it is not said twice.
	_check("the settings head the section with the presets",
		[page.body.find_children("preset_*", "CheckButton", true, false).size(),
			page.body.find_child("preset_calm", true, false) != null], [Access.presets().size() - 1, false])
	var calm: CheckButton = page.body.find_child("calm", true, false)
	calm.grab_focus()
	calm.button_pressed = true
	await _frames(3)
	focus = get_viewport().gui_get_focus_owner()
	_check("calm greys out what it holds, the focus stays", [(page.body.find_child("flashes", true, false) as CheckButton).disabled,
		String(focus.name) if focus else ""], [true, "calm"])
	Settings.set_value("calm", false)
	page.queue_free()


# --- Layout ----------------------------------------------------------------------

func _check_layouts(at: String) -> void:
	var menu: MainMenu = await _open(MainMenu.new())
	_fits(at, "main menu", menu)
	menu._join_row.visible = true
	await _frames(3)
	_fits(at, "main menu with the address", menu)
	menu._join_row.visible = false
	menu._play.pressed.emit()
	await _frames(3)
	_fits(at, "character choice", menu.select)
	menu.show_home()
	for page: String in ["open_settings", "open_mods", "open_stats", "open_items"]:
		if not menu.has_method(page):
			continue
		var opened: Variant = menu.call(page)
		await _frames(3)
		var modal := opened as Control if opened is Control else _top_modal(menu)
		_fits(at, page, modal)
		if modal:
			modal.queue_free()
		await _frames(2)
	var offer := AccessOffer.new()
	menu.add_child(offer)
	await _frames(3)
	_fits(at, "first-start offer", offer)
	offer.queue_free()
	await _frames(1)
	var dialog := menu.open_join_dialog({"missing": ["x"], "download": [{"id": "x", "version": "1.0.0", "repo": "a/b"}],
		"enable": [], "disable": [], "mod_set": []})
	await _frames(3)
	_fits(at, "join dialog", dialog)
	await _close()

	var lobby := LobbyScreen.new()
	lobby.addresses = PackedStringArray(["192.168.1.20:27100"])
	lobby.server_mods = [{"id": "core", "name": "Core", "version": "1.0.0", "side": "both"}]
	await _open(lobby)
	var members := []
	for i in 8:
		members.append([i + 1, "Игрок с длинным именем %d" % i, "", i % 2 == 0, i == 0])
	lobby.show_state({"open": true, "countdown": 0.0, "host_known": true, "members": members,
		"settings": {"max_players": 8, "friendly_fire": false, "max_enemies": 300, "mode": "story"}}, 1)
	await _frames(3)
	_fits(at, "lobby", lobby)
	lobby.open_modes()
	for tab: String in GameModeDef.TABS:
		lobby.mode_picker.open_tab(tab)
		await _frames(2)
		_fits(at, "lobby's choice of modes, %s" % tab, lobby.mode_picker)
	await _close()

	var game: GameMenu = await _open(GameMenu.new())
	_fits(at, "in-game menu", game)
	game.open_settings()
	await _frames(3)
	_fits(at, "settings in a match", _top_modal(game))
	await _close()

	var summary: RunSummaryScreen = await _open(RunSummaryScreen.new())
	summary.lobby_button.visible = true
	var players := []
	for i in 4:
		players.append({"name": "Игрок %d" % i, "kills": 100, "damage": 12345, "taken": 999, "deaths": 1, "picked": 7,
			"items": [["armor_plate", 3], ["spear", 1]], "more_items": 0, "best": ["armor_plate", 500],
			"killer": ["spider", [["armor_plate", 1]]], "lines": []})
	summary.show_summary({"won": false, "time": 1000.0, "difficulty": 3.5, "players": players, "lines": []})
	await _frames(3)
	_fits(at, "end screen", summary)
	await _close()
	await _check_hud(at)


## The HUD and the sheet have nothing to scroll them into view with: their parts stay on the canvas and apart.
func _check_hud(at: String) -> void:
	if not _world.players.has(1):
		Net.accepted_peers[1] = "Me"
		var made := _world._create_player(1, "Me", true, _world.level.player_spawn_point(_world.rng))
		_world.set_character(made, "navij")
		for id: String in Content.items:
			if not Content.items[id].hidden:
				_world.give_item(made, id)
	var me: Player = _world.players[1]
	me.hp = me.stats["max_health"]
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	_world.hud = hud
	hud.refresh_items()
	await _frames(3)
	var canvas := get_viewport().get_visible_rect().grow(1.0)
	var parts: Array[Control] = []
	for id: String in ["gold", "items", "timer", "minimap", "vitals", "abilities", "first_hints"]:
		var c := hud.part(id).control
		if c.is_visible_in_tree():
			parts.append(c)
	var rects := parts.map(func(c: Control) -> Rect2: return c.get_global_transform() * Rect2(Vector2.ZERO, c.size))
	for i in parts.size():
		_check("%s: HUD %s is on the canvas %s" % [at, parts[i].name, rects[i]], canvas.encloses(rects[i]), true)
		for j in i:
			_check("%s: HUD %s and %s stand apart (%s, %s)" % [at, parts[j].name, parts[i].name, rects[j], rects[i]],
				(rects[i] as Rect2).intersects(rects[j]), false)
	TestPad.button(JOY_BUTTON_BACK, true)
	await _frames(3)
	TestPad.button(JOY_BUTTON_BACK, false)
	await _frames(3)
	var sheet := hud._sheet
	_check("%s: the sheet opens" % at, sheet.visible, true)
	for i in sheet._panels.size():
		var r: Rect2 = sheet._panels[i].get_global_rect()
		_check("%s: sheet panel %d is on the canvas %s" % [at, i, r], canvas.encloses(r), true)
		for j in i:
			_check("%s: sheet panels %d and %d stand apart" % [at, j, i], r.intersects(sheet._panels[j].get_global_rect()), false)
	var out: PackedStringArray = []
	_outside(sheet, canvas, out)
	_check("%s: the sheet's parts fit" % at, "\n    ".join(out.slice(0, 6)), "")
	TestPad.button(JOY_BUTTON_BACK, true)
	await _frames(3)
	TestPad.button(JOY_BUTTON_BACK, false)
	await _frames(2)
	me.sheet_open = false
	_world.hud = null
	hud.queue_free()
	await _frames(3)


func _top_modal(under: Node) -> Control:
	var found: Array = under.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is Modal)
	if found.is_empty():
		found = under.get_parent().get_children().filter(func(c: Node) -> bool: return c is Modal)
	return found.back() if not found.is_empty() else null


## Everything that can be read or pressed is on the canvas, or in a list that scrolls and is on it.
func _fits(at: String, what: String, screen: Control) -> void:
	if screen == null:
		_check("%s: %s opens" % [at, what], false, true)
		return
	var canvas := get_viewport().get_visible_rect().grow(1.0)
	var out: PackedStringArray = []
	_outside(screen, canvas, out)
	_check("%s: %s fits %s" % [at, what, canvas.size.round()], "\n    ".join(out.slice(0, 6)), "")


func _outside(node: Node, canvas: Rect2, out: PackedStringArray) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is ScrollContainer:
		var list: ScrollContainer = node
		if not canvas.encloses(list.get_global_rect()):
			out.append("list %s %s" % [list.get_path().get_name(list.get_path().get_name_count() - 1), list.get_global_rect()])
		elif list.size.y < 90.0:
			out.append("a list only %d high" % list.size.y)
		return
	if (node is BaseButton or node is Slider or node is LineEdit or node is Label or node is RichTextLabel):
		var c: Control = node
		var r := c.get_global_rect()
		if r.size.x > 0.0 and r.size.y > 0.0 and not canvas.encloses(r):
			out.append("%s \"%s\" %s" % [c.get_class(), str(c.get("text") if "text" in c else "").left(30), r])
		return
	for child in node.get_children():
		_outside(child, canvas, out)


# --- Helpers ---------------------------------------------------------------------

func _open(screen: Control) -> Control:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_layer.add_child(screen)
	await _frames(3)
	return screen


func _close() -> void:
	_layer.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	if typeof(got) != typeof(want) or got != want:
		_failed += 1
		printerr("[test] accessibility: %s: got %s, want %s" % [what, got, want])
