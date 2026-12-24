extends Node
## Changing the interface from mods: two real packs, written here, hide, move, restyle and replace different parts
## of the HUD and theme the whole interface; the screens' hooks hand out their boxes. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ui_modding.gd

const DT := 1.0 / 60.0
const BONE := Color("#ff8800")
## The first mod: its own colours and a slab of its own, the map hidden, the money moved, the health bar replaced.
const LOOK := """extends ModBase

func _mod_init() -> void:
	api.ui_theme({"colors": {"bone": Color("#ff8800")}, "fonts": {"display": "res://assets/fonts/SofiaSansExtraCondensed-Italic.ttf"}})
	api.on("ui.theme", func(ctx: Dictionary) -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.BLUE
		(ctx.theme as Theme).set_stylebox("panel", "InkPanel", box))
	api.on("hud.ready", func(ctx: Dictionary) -> void:
		var hud: Hud = ctx.hud
		hud.part("minimap").hide()
		hud.part("gold").place(Control.PRESET_BOTTOM_RIGHT, Vector2(-30, -200))
		var bar := ProgressBar.new()
		bar.name = "ModHealth"
		bar.custom_minimum_size = Vector2(300, 20)
		hud.part("health_bar").replace(bar)
		hud.part("crosshair").replace(ColorRect.new()))
"""
## The second: other parts.
const MORE := """extends ModBase

func _mod_init() -> void:
	api.ui_theme({"colors": {"mana": Color.GREEN}})
	api.on("hud.ready", func(ctx: Dictionary) -> void:
		var hud: Hud = ctx.hud
		hud.part("mana").place(Control.PRESET_CENTER_TOP, Vector2(0, 40))
		hud.part("team").hide()
		hud.part("abilities").control.modulate = Color(1, 0, 0)
		var label := Label.new()
		label.name = "ModBoss"
		hud.part("boss_bar").replace(label))
	api.on("hud.toast", func(ctx: Dictionary) -> void:
		if ctx.text == "quiet":
			ctx.cancel = true
		else:
			ctx.text = "[%s]" % ctx.text)
"""

var _failed := 0
var _frames := 0
var _world: World
var _dir := OS.get_temp_dir().path_join("dd_ui_%d" % OS.get_process_id())


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	DirAccess.make_dir_recursive_absolute(_dir)
	_pack("ui_look", LOOK)
	_pack("ui_more", MORE)
	Mods.load_all("client")
	UiTheme.install()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_process(false)
	_run()


func _run() -> void:
	_check("both mods load without a complaint", Mods.problems, [])
	_check_theme()
	_setup_world()
	await get_tree().process_frame
	_check_parts()
	_check_toasts()
	_check_screens()
	_check_reset()
	print("[test] ui_modding: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_theme() -> void:
	_check("a mod's colour", UiStyle.bone, BONE)
	_check("... and those that follow it", [UiStyle.text, UiStyle.hp, UiStyle.dim], [BONE, BONE, Color(BONE, 0.6)])
	_check("... one set on its own stays", [UiStyle.mana, UiStyle.barrier], [Color.GREEN, Ink.SPIRIT])
	var theme := ThemeDB.get_default_theme()
	_check("Godot's controls take them", theme.get_color("font_color", "Label"), BONE)
	_check("the mod's slab is in the theme", theme.get_stylebox("panel", "InkPanel") is StyleBoxFlat, true)
	var slab := InkPanel.make()
	add_child(slab)
	_check("... and the slabs see it", slab.has_theme_stylebox("panel", "InkPanel"), true)
	slab.free()


func _setup_world() -> void:
	_world = World.new()
	add_child(_world)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.level.build(1, false)
	Effects.build_table()
	_world.enemy_view = EnemyView.new()
	_world.add_child(_world.enemy_view)
	_world.enemy_view.setup(false, _world.level)
	var me := Player.new()
	me.setup(_world, 1, "A", true, false)
	_world.add_child(me)
	me.set_process(false)
	_world.players[1] = me
	_world.local_player = me
	_world.hud = Hud.new()
	_world.add_child(_world.hud)
	_world.hud.world = _world
	_world.hud.set_process(false)
	Hooks.emit("hud.ready", {"world": _world, "hud": _world.hud})
	_world.hud._process(DT)


func _check_parts() -> void:
	var hud := _world.hud
	var names := hud.part_names()
	for n: String in ["vitals", "health_number", "health_bar", "mana", "abilities", "gold", "items", "timer",
			"difficulty", "boss_bar", "crosshair", "hit_marker", "minimap", "team", "pickup"]:
		_check("there is a part " + n, n in names, true)

	_check("the map is hidden", hud._minimap.is_visible_in_tree(), false)
	_check("the team too", hud._team_box.is_visible_in_tree(), false)
	_check("the rest of the HUD is not", [hud._items_box.is_visible_in_tree(), hud._abilities.is_visible_in_tree()],
		[true, true])

	var gold := hud.part("gold")
	var screen := get_viewport().get_visible_rect()
	var at := gold.control.get_global_rect()
	_check("the money is bottom right", at.get_center().x > screen.size.x * 0.5 and at.get_center().y > screen.size.y * 0.5,
		true)
	_check("... and on screen", screen.encloses(at), true)

	var health := hud.part("health_bar")
	var bar := health.replacement
	_check("the mod's health bar stands in place of the game's",
		[bar.is_visible_in_tree(), health.control.is_visible_in_tree()], [true, false])
	_check("... inside the vitals", hud.part("vitals").control.is_ancestor_of(bar), true)
	_check("the mana left the vitals", hud.part("vitals").control.is_ancestor_of(hud.part("mana").control), false)
	_check("... and is up in the middle", hud.part("mana").control.get_global_rect().position.y < screen.size.y * 0.3, true)
	_check("... under the sheet and the end screen", hud.part("mana").control.get_parent().get_index() < hud._sheet.get_index(),
		true)
	_check("the abilities are tinted", hud._abilities.modulate, Color(1, 0, 0))
	_check("the crosshair is the mod's, the hit marker the game's",
		[hud.part("crosshair").replacement is ColorRect, hud.hit_marker.is_visible_in_tree()], [true, true])

	var boss := hud.part("boss_bar")
	_check("no boss, no replacement of its bar", boss.replacement.is_visible_in_tree(), false)
	hud._boss_bar.visible = true
	boss.sync()
	_check("... with a boss it shows", boss.replacement.is_visible_in_tree(), true)

	# Dead: the own parts go, the mod's replacements and the moved mana with them.
	_world.local_player.alive = false
	hud._process(DT)
	_check("dead: no health, mana or crosshair", [bar.is_visible_in_tree(),
		hud.part("mana").control.is_visible_in_tree(), hud.part("crosshair").replacement.is_visible_in_tree()],
		[false, false, false])
	_check("... the moved money stays", gold.control.is_visible_in_tree(), true)
	_world.local_player.alive = true
	hud._process(DT)
	_check("alive: back", [bar.is_visible_in_tree(), hud.part("mana").control.is_visible_in_tree()], [true, true])

	hud.part("minimap").show()
	_check("a hidden part comes back", hud._minimap.is_visible_in_tree(), true)
	var second := Label.new()
	health.replace(second)
	_check("a second replacement takes over", [health.replacement, bar.is_queued_for_deletion()], [second, true])


func _check_toasts() -> void:
	var toasts: Control = _world.hud._toasts
	_world.hud.toast("quiet")
	_check("a mod cancels a message", toasts.get_child_count(), 0)
	_world.hud.toast("loud")
	_check("... or rewords it", (toasts.get_child(0) as Label).text, "[LOUD]")
	var taken: Array = []
	Hooks.on("hud.pickup", func(ctx: Dictionary) -> void:
		taken.append(ctx.item.id)
		ctx.cancel = true)
	_world.hud.pickup(Content.items.values()[0])
	_check("... or shows the pickup its own way", [taken.size(), _world.hud._pickup.visible], [1, false])


func _check_screens() -> void:
	var seen: Dictionary = {}
	for event: String in ["pause.ready", "select.ready", "select.picked", "settings.page", "mods.page",
			"summary.shown", "spectator.changed"]:
		Hooks.on(event, func(ctx: Dictionary) -> void: seen[event] = ctx.duplicate())

	var menu := GameMenu.new()
	add_child(menu)
	_check("the pause menu hands out its column", (seen["pause.ready"].box as Node).get_node("Leave") is Button, true)
	menu.free()

	var select := CharacterSelect.new()
	add_child(select)
	_check("the character selection", [seen["select.ready"].box.get_child_count(), seen["select.picked"].box],
		[Content.characters.values().filter(func(d: CharacterDef) -> bool: return d.selectable).size(),
			seen["select.ready"].info])
	select.free()

	var settings := SettingsMenu.new()
	add_child(settings)
	_check("the settings", seen["settings.page"].box, settings.body)
	settings.free()

	var mods := ModsMenu.new()
	add_child(mods)
	_check("the mods page", seen["mods.page"].box, mods.body)
	mods.free()

	var end := RunSummaryScreen.new()
	add_child(end)
	end.show_summary({"won": true, "time": 65.0, "difficulty": 2.0, "lines": [], "players": []})
	_check("the end screen", [seen["summary.shown"].summary.won, seen["summary.shown"].footer.has_node("Again")],
		[true, true])
	end.free()

	_world.local_player.alive = false
	_world.hud._process(DT)
	_check("the spectator's panel", seen["spectator.changed"].panel, _world.hud.spectator_panel)
	_world.local_player.alive = true


func _check_reset() -> void:
	UiStyle.reset()
	_check("without mods the game's own colours", [UiStyle.bone, UiStyle.mana, UiStyle.hp], [Ink.BONE, Ink.SPIRIT, Ink.BONE])
	_check("... in Godot's controls too", ThemeDB.get_default_theme().get_color("font_color", "Label"), Ink.BONE)
	var hud := Hud.new()
	add_child(hud)
	_check("... and a HUD nobody touched has no slots in it",
		hud.find_children("*Slot", "MarginContainer", true, false), [])
	hud.free()


func _pack(id: String, script: String) -> void:
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join(id + ".pck"))
	packer.add_file_from_buffer("res://mods/%s/mod.json" % id, JSON.stringify({"id": id, "version": "1.0.0",
		"api": ModApi.VERSION, "side": "client"}).to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/%s/main.gd" % id, script.to_utf8_buffer())
	packer.flush()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
