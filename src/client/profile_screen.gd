class_name ProfileScreen
extends Modal
## The statistics page of the main menu: what the local profile (Profile) holds. Items found show their
## icons, the others only a silhouette. Mods add to it through "profile.page".

const SECTION_SIZE := 28


func _ready() -> void:
	Relang.watch(self, func() -> void:
		Modal.clear(self)
		_fill())
	_fill()


func _fill() -> void:
	build("STATS_TITLE", 780.0)
	add_button("STATS_BACK", queue_free)
	var data := Profile.snapshot()
	if Profile.newer:
		add_text(tr("STATS_NEWER"), UiStyle.gold)
	if data.totals.runs == 0:
		add_text(tr("STATS_EMPTY"), UiStyle.text_dim)
	_numbers(data)
	_best(data)
	_characters(data)
	_totals(data)
	_options("STATS_DIFFICULTIES", data.difficulty_runs, data.difficulty_wins,
		RunOptions.difficulties().map(func(d: DifficultyDef) -> String: return d.id), Content.difficulties)
	_options("STATS_MODIFIERS", data.modifier_runs, data.modifier_wins, Content.modifiers.keys(), Content.modifiers)
	_items(data)
	_counts("STATS_ENEMIES", data.enemies_killed)
	_counts("STATS_BOSSES", data.bosses_beaten)
	Hooks.emit("profile.page", {"screen": self, "box": body, "profile": data})


## The few numbers that tell the most, large, side by side.
func _numbers(data: Dictionary) -> void:
	var t: Dictionary = data.totals
	var row := HFlowContainer.new()
	row.name = "Numbers"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	body.add_child(row)
	var rate := tr("STATS_WIN_RATE") % roundi(100.0 * t.wins / t.runs) if t.runs > 0 else ""
	for entry: Array in [["STATS_RUNS", grouped(t.runs), ""], ["STATS_WINS", grouped(t.wins), rate],
			["STATS_KILLS", grouped(t.kills), ""], ["STATS_PLANETS", grouped(t.planets), ""],
			["STATS_PLAY_TIME", _span(t.play_time), ""]]:
		var plate := _plate(row, hash(entry[0]) % 89)
		plate.custom_minimum_size.x = 128.0
		plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box: VBoxContainer = plate.get_child(0)
		box.add_theme_constant_override("separation", -6)
		var number := HudStyle.caption(40, UiStyle.bone)
		number.text = entry[1]
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(number)
		for line: String in [tr(entry[0]), entry[2]]:
			var small := HudStyle.label(14, 400, UiStyle.text_dim)
			small.text = line
			small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			small.visible = line != ""
			box.add_child(small)


## The best run there has been, as a card of its own, with the records under it.
func _best(data: Dictionary) -> void:
	# A profile written before the best run was kept still has its last runs.
	var run: Dictionary = data.best_run
	for recent: Dictionary in data.recent_runs:
		if Profile.better(recent, run):
			run = recent
	if run.is_empty():
		return
	var who: CharacterDef = Content.characters.get(str(run.get("character", "")))
	var accent := who.color if who else UiStyle.spirit
	var card := _plate(body, 23, accent)
	card.name = "BestRun"
	var box: VBoxContainer = card.get_child(0)
	box.add_theme_constant_override("separation", 0)
	var kind := HudStyle.label(14, 600, UiStyle.text_dim)
	kind.text = tr("STATS_BEST_RUN").to_upper()
	box.add_child(kind)
	var head := UiTheme.heading("%s · %s" % [Describe.label(who.name_key, who.id) if who else str(run.get("character", "")),
		tr("STATS_RUN_WON" if bool(run.get("won", false)) else "STATS_RUN_LOST")], 34)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(head)
	var facts: PackedStringArray = [tr("STATS_RUN_PLANETS") % int(run.get("planets", 0)),
		tr("STATS_RUN_KILLS") % grouped(int(run.get("kills", 0)))]
	var seconds := float(run.get("time", run.get("play_time", 0.0)))
	if seconds > 0.0:
		facts.append(time_text(seconds))
	if float(run.get("difficulty", 0.0)) > 0.0:
		facts.append(tr("STATS_RUN_DIFFICULTY") % float(run.difficulty))
	var line := HudStyle.caption(20, UiStyle.bone)
	line.text = " · ".join(facts)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	var rule := UiTheme.rule()
	rule.color = Color(accent, 0.7)
	box.add_child(rule)
	var best: Dictionary = data.best
	var records := HFlowContainer.new()
	records.add_theme_constant_override("h_separation", 24)
	box.add_child(records)
	for entry: Array in [["STATS_LONGEST_RUN", time_text(best.longest_run) if best.longest_run > 0.0 else "—"],
			["STATS_FASTEST_WIN", time_text(best.fastest_win) if best.fastest_win > 0.0 else "—"],
			["STATS_HIGHEST_DIFFICULTY", "%.1f" % best.highest_difficulty if best.highest_difficulty > 0.0 else "—"],
			["STATS_MOST_PLANETS", "%d" % best.most_planets if best.most_planets > 0.0 else "—"]]:
		var pair := HBoxContainer.new()
		var key := HudStyle.label(14, 400, UiStyle.text_dim)
		key.text = tr(entry[0])
		pair.add_child(key)
		var value := HudStyle.label(15, 800, UiStyle.bone)
		value.text = entry[1]
		pair.add_child(value)
		records.add_child(pair)


## The heroes: how much of all runs each had, and how many of those were won, as bars.
func _characters(data: Dictionary) -> void:
	body.add_child(_section(tr("STATS_CHARACTERS")))
	var grid := _grid(body)
	grid.name = "Heroes"
	grid.columns = 3
	grid.add_theme_constant_override("v_separation", 4)
	var ids: Array = Content.characters.keys().filter(func(id: String) -> bool:
		return (Content.characters[id] as CharacterDef).selectable or data.characters.has(id))
	# One of a mod that is gone keeps its line.
	for id: String in data.characters:
		if id not in ids:
			ids.append(id)
	var most := 1
	var all := 0
	for id: String in data.characters:
		most = maxi(most, int(data.characters[id].runs))
		all += int(data.characters[id].runs)
	for id: String in ids:
		var def: CharacterDef = Content.characters.get(id)
		var counts: Dictionary = data.characters.get(id, {"runs": 0, "wins": 0})
		var hero := HudStyle.label(17, 600, UiStyle.bone)
		hero.text = Describe.label(def.name_key, id) if def else id
		var portrait := HudStyle.portrait(def, 32.0)
		if portrait:
			var who := HBoxContainer.new()
			who.add_theme_constant_override("separation", 8)
			who.add_child(portrait)
			who.add_child(hero)
			grid.add_child(who)
		else:
			grid.add_child(hero)
		var bar := Share.new(def.color if def else UiStyle.spirit, float(counts.runs) / most, float(counts.wins) / most)
		grid.add_child(bar)
		var told := HudStyle.label(14, 400, UiStyle.text_dim)
		told.text = tr("STATS_CHARACTER").format([counts.runs, counts.wins])
		if all > 0:
			told.text = "%d%% · %s" % [roundi(100.0 * counts.runs / all), told.text]
		told.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(told)


func _totals(data: Dictionary) -> void:
	body.add_child(_section(tr("STATS_TOTALS")))
	var grid := _grid(body)
	for key: String in ["deaths", "damage"]:
		_row(grid, tr("STATS_" + key.to_upper()), grouped(data.totals[key]))


## A torn plate with a column inside it; `edge`: the colour of a stroke down its left side.
func _plate(parent: Control, seed_of: int, edge: Color = Color.TRANSPARENT) -> PanelContainer:
	var plate := PanelContainer.new()
	var back := InkBox.make(UiStyle.raised, Vector2(14, 8), Vector2(8, 8), seed_of)
	back.rough = 2.5
	if edge.a > 0.0:
		back.set_content_margin(SIDE_LEFT, 24.0)
	plate.add_theme_stylebox_override("panel", back)
	parent.add_child(plate)
	var box := VBoxContainer.new()
	plate.add_child(box)
	if edge.a > 0.0:
		plate.draw.connect(func() -> void:
			Ink.paint_slab(plate.get_canvas_item(), Rect2(8.0, 10.0, 5.0, plate.size.y - 20.0), edge, Vector2.ZERO, 1.5, 3))
	return plate


## 91243 -> "91 243".
static func grouped(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = " " + digits.right(3) + out
		digits = digits.left(-3)
	return ("-" if n < 0 else "") + digits + out


## Time in play as one would say it: whole hours, or minutes under an hour.
func _span(seconds: float) -> String:
	if seconds >= 3600.0:
		return tr("STATS_HOURS") % int(seconds / 3600.0)
	return tr("STATS_MINUTES") % int(seconds / 60.0)


## Runs and wins by difficulty or by modifier: those played, in the order of the lobby.
func _options(title: String, runs: Dictionary, wins: Dictionary, order: Array, defs: Dictionary) -> void:
	if runs.is_empty():
		return
	body.add_child(_section(tr(title)))
	var grid := _grid(body)
	var ids := order.filter(func(id: String) -> bool: return runs.has(id))
	# One of a mod that is gone keeps its line.
	for id: String in runs:
		if id not in ids:
			ids.append(id)
	for id: String in ids:
		var def: Variant = defs.get(id)
		_row(grid, Describe.label(def.name_key, id) if def else id,
			tr("STATS_CHARACTER").format([runs[id], int(wins.get(id, 0))]))


func _items(data: Dictionary) -> void:
	var defs: Array = Content.items.values().filter(func(d: ItemDef) -> bool: return not d.hidden and not d.archived)
	var found: int = defs.filter(func(d: ItemDef) -> bool: return d.id in data.items_found).size()
	body.add_child(_section(tr("STATS_ITEMS").format([found, defs.size()])))
	var flow := HFlowContainer.new()
	flow.name = "Items"
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	body.add_child(flow)
	for def: ItemDef in defs:
		var known: bool = def.id in data.items_found
		var icon: HudWidgets.ItemIcon = HudWidgets.ItemIcon.new(def, 1) if known else Silhouette.new(def)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.focus_mode = Control.FOCUS_ALL  # a gamepad reads its tip by focusing it
		icon.tooltip_text = Describe.label(def.name_key, def.id) if known else tr("STATS_UNKNOWN_ITEM")
		if def.pack != "":
			icon.tooltip_text += "\n" + Content.pack_name(def)
		flow.add_child(icon)


func _counts(title: String, counts: Dictionary) -> void:
	body.add_child(_section(tr(title)))
	if counts.is_empty():
		add_text(tr("STATS_NONE"), UiStyle.text_dim)
		return
	var grid := _grid(body)
	var ids := counts.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	for id: String in ids:
		var def: EnemyDef = Content.enemies.get(id)
		var row := _row(grid, Describe.label(def.name_key, id) if def else id, str(counts[id]))
		# A line about it, where the game or a mod has one.
		var lore := def.name_key + "_LORE" if def else ""
		if def and tr(lore) != lore:
			row.tooltip_text = tr(lore)
			row.mouse_filter = Control.MOUSE_FILTER_PASS


func _section(text: String) -> Label:
	var heading := UiTheme.heading(text, SECTION_SIZE)
	heading.set_meta("section", true)
	return heading


func pad_tab(step: int) -> void:
	jump_section(step)


func _grid(parent: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 0)
	parent.add_child(grid)
	return grid


## Returns the label of the key.
func _row(grid: GridContainer, key: String, value: String) -> Label:
	var name_label := HudStyle.label(16, 400, UiStyle.dim)
	name_label.text = key
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(name_label)
	var value_label := HudStyle.caption(20)
	value_label.text = value
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(value_label)
	return name_label


## 75 -> "01:15", 3700 -> "1:01:40".
static func time_text(seconds: float) -> String:
	var s := int(seconds)
	if s < 3600:
		return "%02d:%02d" % [s / 60, s % 60]
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60]


## A bar of the heroes: how long by the runs, and the won part of it in full colour.
class Share:
	extends Control

	var _color: Color
	var _runs: float
	var _wins: float

	func _init(color: Color, runs: float, wins: float) -> void:
		_color = color
		_runs = runs
		_wins = wins
		custom_minimum_size = Vector2(80, 14)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		Ink.paint_stroke(get_canvas_item(), box, UiStyle.track, 0.0, 1.0, false, 2)
		Ink.paint_stroke(get_canvas_item(), box, Color(_color, 0.45), 0.0, _runs, false, 2)
		Ink.paint_stroke(get_canvas_item(), box, _color, 0.0, _wins, false, 2)


## An item not found yet: the shape of its icon, dim, and nothing that would name it.
class Silhouette:
	extends HudWidgets.ItemIcon

	func _init(def: ItemDef, p_side: float = SIDE) -> void:
		super(def, 1, p_side)
		color = Color(UiStyle.bone, 0.16)
		mono = "?"
		if tex and HudStyle.is_picture(tex):
			tex = HudStyle.shape_of(tex)
