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
	build("STATS_TITLE")
	add_button("STATS_BACK", queue_free)
	var data := Profile.snapshot()
	if Profile.newer:
		add_text(tr("STATS_NEWER"), UiStyle.gold)
	if data.totals.runs == 0:
		add_text(tr("STATS_EMPTY"), UiStyle.text_dim)
	_totals(data)
	_characters(data)
	_options("STATS_DIFFICULTIES", data.difficulty_runs, data.difficulty_wins,
		RunOptions.difficulties().map(func(d: DifficultyDef) -> String: return d.id), Content.difficulties)
	_options("STATS_MODIFIERS", data.modifier_runs, data.modifier_wins, Content.modifiers.keys(), Content.modifiers)
	_items(data)
	_counts("STATS_ENEMIES", data.enemies_killed)
	_counts("STATS_BOSSES", data.bosses_beaten)
	Hooks.emit("profile.page", {"screen": self, "box": body, "profile": data})


func _totals(data: Dictionary) -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 48)
	body.add_child(columns)
	var t: Dictionary = data.totals
	var best: Dictionary = data.best
	var rows: Array = []
	for key: String in ["runs", "wins", "planets", "deaths", "kills", "damage"]:
		rows.append(["STATS_" + key.to_upper(), str(t[key])])
	rows.append(["STATS_PLAY_TIME", time_text(t.play_time)])
	columns.add_child(_column("STATS_TOTALS", rows))
	columns.add_child(_column("STATS_BEST", [
		["STATS_LONGEST_RUN", time_text(best.longest_run) if best.longest_run > 0.0 else "—"],
		["STATS_HIGHEST_DIFFICULTY", "%.1f" % best.highest_difficulty if best.highest_difficulty > 0.0 else "—"],
		["STATS_FASTEST_WIN", time_text(best.fastest_win) if best.fastest_win > 0.0 else "—"],
		["STATS_MOST_PLANETS", "%d" % best.most_planets if best.most_planets > 0.0 else "—"]]))


func _column(title: String, rows: Array) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_section(tr(title)))
	var grid := _grid(box)
	for row: Array in rows:
		_row(grid, tr(row[0]), row[1])
	return box


func _characters(data: Dictionary) -> void:
	body.add_child(_section(tr("STATS_CHARACTERS")))
	var grid := _grid(body)
	var ids: Array = Content.characters.keys().filter(func(id: String) -> bool:
		return (Content.characters[id] as CharacterDef).selectable or data.characters.has(id))
	# One of a mod that is gone keeps its line.
	for id: String in data.characters:
		if id not in ids:
			ids.append(id)
	for id: String in ids:
		var def: CharacterDef = Content.characters.get(id)
		var counts: Dictionary = data.characters.get(id, {"runs": 0, "wins": 0})
		_row(grid, Describe.label(def.name_key, id) if def else id,
			tr("STATS_CHARACTER").format([counts.runs, counts.wins]))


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


## An item not found yet: the shape of its icon, dim, and nothing that would name it.
class Silhouette:
	extends HudWidgets.ItemIcon

	func _init(def: ItemDef, p_side: float = SIDE) -> void:
		super(def, 1, p_side)
		color = Color(UiStyle.bone, 0.16)
		mono = "?"
		if tex and HudStyle.is_picture(tex):
			tex = HudStyle.shape_of(tex)
