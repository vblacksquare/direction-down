class_name ConsoleClientCommands
## The game's own commands that run in the player's game (CommandDef, side "client"): help, settings, the connection.


static func list() -> Array[CommandDef]:
	var out: Array[CommandDef] = []
	for row: Array in [
		["help", "command?:command", _help],
		["list", "kind:kind filter?:word", _list],
		["clear", "", Callable()],  # ConsoleWindow
		["set", "setting:setting value?:word", _setting],
		["hud", "on?:toggle", _hud],
		["fps", "", _fps],
		["mods", "", func(ctx: Dictionary) -> String: return _lines(ModDev.command(ctx.console, "mods", ""))],
		["modcost", "what?:on|off", func(ctx: Dictionary) -> String:
			return _lines(ModDev.command(ctx.console, "modcost", "" if ctx.args.what == null else str(ctx.args.what)))],
		["reload", "mod?:word", func(ctx: Dictionary) -> String:
			return _lines(ModDev.command(ctx.console, "reload", "" if ctx.args.mod == null else str(ctx.args.mod)))],
		["unlocks", "what?:open|close|reset|list", _unlocks],
		["connect", "address:word", func(ctx: Dictionary) -> void: ctx.console.connect_requested.emit(ctx.args.address)],
		["disconnect", "", func(ctx: Dictionary) -> void: ctx.console.leave_requested.emit()],
		["quit", "", func(ctx: Dictionary) -> void: ctx.console.quit_requested.emit()],
	]:
		out.append(CommandDef.new({"id": row[0], "args": row[1], "run": row[2], "side": "client"}))
	return out


static func _lines(lines: Array) -> String:
	return "\n".join(lines.map(Commands.text_of))
## For testing: everything open or everything closed for as long as the game runs, without touching the profile.
static func _unlocks(ctx: Dictionary) -> String:
	var what := str(ctx.args.what) if ctx.args.what != null else "list"
	if what != "list":
		# [the override, what to say]
		var switch: Array = {"open": ["open", "CONSOLE_UNLOCKS_OPEN"], "close": ["closed", "CONSOLE_UNLOCKS_CLOSE"],
			"reset": ["", "CONSOLE_UNLOCKS_RESET"]}[what]
		Achievements.override = switch[0]
		Achievements.send_claim()
		Hooks.emit("unlocks.changed", {})
		return String(TranslationServer.translate(switch[1]))
	var lines := PackedStringArray()
	for def: AchievementDef in Achievements.all():
		lines.append("%s %s %d/%d — %s" % ["+" if Achievements.earned(def.id) else "-", def.id,
			mini(int(Achievements.progress(def, Profile.data)), int(def.goal)), int(def.goal),
			Describe.label(def.name_key, def.id)])
	return "\n".join(lines) if not lines.is_empty() else "—"


static func _help(ctx: Dictionary) -> String:
	var defs := Commands.all()
	if ctx.args.command != null:
		return _described(defs[ctx.args.command])
	return "\n".join(defs.values().map(_described)) + "\n" + String(TranslationServer.translate("CONSOLE_HELP"))


static func _described(def: CommandDef) -> String:
	var text := String(TranslationServer.translate(def.desc_key))
	return def.usage() + ("" if text == def.desc_key else " — " + text)


## The ids commands take, with the names players see.
static func _list(ctx: Dictionary) -> String:
	var defs: Dictionary = Commands.ids()[ctx.args.kind]
	var lines := PackedStringArray()
	for id: String in defs:
		var name := ""
		if defs[id] is Object and defs[id].get("name_key"):
			name = String(TranslationServer.translate(defs[id].name_key)).get_slice("|", 0)  # an elite's has forms
			name = "" if name == defs[id].name_key else name
		if ctx.args.filter == null or str(ctx.args.filter).to_lower() in (id + " " + name).to_lower():
			lines.append(id + (" — " + name if name != "" else ""))
	return "\n".join(lines) if not lines.is_empty() else "—"


static func _setting(ctx: Dictionary) -> Variant:
	var name: String = ctx.args.setting
	if ctx.args.value != null:
		var text: String = ctx.args.value
		var value: Variant = text
		match typeof(Settings.SCHEMA[name][1]):
			TYPE_BOOL:
				if text.to_lower() not in Commands.ON + Commands.OFF:
					return Commands.error("CONSOLE_NO_SUCH", ["on|off", text, "on, off"])
				value = text.to_lower() in Commands.ON
			TYPE_INT, TYPE_FLOAT:
				if not text.is_valid_float():
					return Commands.error("CONSOLE_NOT_NUMBER", [text])
				value = float(text)
		Settings.set_value(name, value)
		Settings.save()
	return ["CONSOLE_VALUE", name, Settings.values[name]]


static func _hud(ctx: Dictionary) -> Variant:
	if ctx.world == null or ctx.world.hud == null:
		return Commands.error("CONSOLE_NOT_IN_MATCH")
	var hud: Hud = ctx.world.hud
	hud.visible = not hud.visible if ctx.args.on == null else ctx.args.on
	return ["CONSOLE_VALUE", "hud", hud.visible]


static func _fps(_ctx: Dictionary) -> String:
	return "%d fps, %.2f ms, %d draw calls, %.0f MB" % [Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0]
