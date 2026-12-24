class_name RunSummaryScreen
extends Control
## The end of a run, over the whole screen: result, time and difficulty, a card per player with what they
## did, and the choice between another run and the menu. Shows what RunStats.summary sends; all numbers and
## the countdown come from the server.
##
## Cards sit side by side (four fit the smallest canvas, 1152 x 648), more wrap and the page scrolls.

signal restart_pressed
signal lobby_pressed
signal menu_pressed

const CARD_WIDTH := 268
const CARD_PADDING := 12
const GAP := 10
const MARGIN := 20
## The buttons under the card, and how wide they are on a screen narrower than NARROW: the votes keep their room.
const BUTTON_WIDE := 190.0
const BUTTON_NARROW := 150.0
const NARROW := 900.0
## The votes' line, and smaller when it takes two: then both stand within the buttons' height.
const STATUS_SIZE := 22
const STATUS_TWO_SIZE := 17
const ICON_GAP := 5
## Seconds before a gamepad can press a button here: the hero died with a thumb on A.
const PAD_ARM := 1.0
## The screen opens in order: the result, the facts, then the cards one after another while their numbers count up.
## Nothing waits for it: the buttons are there at once. All at once with "menu motion" off.
const CARDS_FROM := 0.35
const CARD_STEP := 0.12
const FADE := 0.3
const COUNT_TIME := 1.1
## The stats of which the most among the players is marked.
const RACED: Array[String] = ["kills", "damage", "picked"]
## More players than one row of cards holds get smaller numbers, so that the next row shows more of itself.
const ROOMY_CARDS := 4

var again_button: Button
var menu_button: Button
var lobby_button: Button
var cards: HFlowContainer

var _title: Label
var _facts: Label
var _team_lines: VBoxContainer
var _footer: HBoxContainer
var _status: Label
var _scroll: ScrollContainer
var _shade: ColorRect
## How much the backdrop dims what is behind the screen, 0 to 1.
const SHADE := 0.92
var _ready_count := 0
var _total := 0
var _time_left := 0.0
var _shown_for := 0.0
## What show_summary was last given.
var _summary: Dictionary = {}
var _local_name := ""
## [label, number]: the numbers that count up.
var _counting: Array = []
var _revealing := false
## Stat -> the most any player has of it; empty with one player.
var _most: Dictionary = {}
var _crowded := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	add_to_group(PadNav.GROUP)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade = UiTheme.backdrop(SHADE)
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.name = "Page"
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	margin.add_child(column)

	_title = UiTheme.heading("", 46)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_facts = HudStyle.caption(20, UiStyle.dim)
	_facts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_facts)
	column.add_child(UiTheme.rule())

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", GAP)
	# Few cards stand in the middle of the page, not under its head.
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	_scroll.add_child(body)
	cards = HFlowContainer.new()
	cards.alignment = FlowContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("h_separation", GAP)
	cards.add_theme_constant_override("v_separation", GAP)
	body.add_child(cards)
	_team_lines = VBoxContainer.new()
	body.add_child(_team_lines)

	column.add_child(UiTheme.rule())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_status = HudStyle.caption(STATUS_SIZE)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_constant_override("line_spacing", -4)
	footer.add_child(_status)
	_footer = footer
	again_button = _button("RUN_AGAIN", func() -> void:
		_disable_votes()
		restart_pressed.emit())
	UiTheme.primary(again_button)
	again_button.name = "Again"
	footer.add_child(again_button)
	# Shown when the server has a lobby: a vote for it, before the next run.
	lobby_button = _button("RUN_LOBBY", func() -> void:
		_disable_votes()
		lobby_pressed.emit())
	lobby_button.visible = false
	lobby_button.name = "Lobby"
	footer.add_child(lobby_button)
	menu_button = _button("RUN_MENU", menu_pressed.emit)
	menu_button.name = "Menu"
	footer.add_child(menu_button)
	resized.connect(_fit_buttons)
	_fit_buttons()
	Relang.watch(self, _retext)


## The language changed: the screen is written again, with the votes and the buttons as they were ("summary.shown").
func _retext() -> void:
	again_button.text = tr("RUN_AGAIN").to_upper()
	lobby_button.text = tr("RUN_LOBBY").to_upper()
	menu_button.text = tr("RUN_MENU").to_upper()
	if not visible or _summary.is_empty():
		return
	var voted := [again_button.disabled, lobby_button.disabled, _total, _scroll.scroll_vertical, _shown_for]
	show_summary(_summary, _local_name)
	again_button.disabled = voted[0]
	lobby_button.disabled = voted[1]
	_total = voted[2]
	_scroll.scroll_vertical = voted[3]
	_shown_for = voted[4]
	if _total > 0:
		_show_status()


## Over the picture of an ending (RunEnding) the screen dims less and the picture stays behind it; 0: the usual.
func over_picture(alpha: float) -> void:
	_shade.color.a = alpha if alpha > 0.0 else SHADE
	_shade.modulate.a = 1.0
	if alpha > 0.0 and Settings.values.menu_motion:
		_shade.modulate.a = 0.0
		create_tween().tween_property(_shade, "modulate:a", 1.0, 0.8)


## `local_name` marks this player's own card.
func show_summary(summary: Dictionary, local_name: String = "") -> void:
	_summary = summary
	_local_name = local_name
	# A mode or a mod may say it otherwise ("run.summary").
	var title := str(summary.get("title", ""))
	_title.text = tr(title if title != "" else ("RUN_WON" if summary.won else "RUN_LOST")).to_upper()
	_title.add_theme_color_override("font_color", UiStyle.spirit if summary.won else UiStyle.blood)
	# One team of several has won: everybody reads which.
	var winner: TeamDef = Content.teams.get(summary.get("winner_team", ""))
	if winner and title == "":
		_title.text = (tr("RUN_TEAM_WON") % tr(winner.name_key)).to_upper()
		_title.add_theme_color_override("font_color", TeamLook.color_of(winner))
	var t := int(summary.time)
	var facts: PackedStringArray = [tr("RUN_TIME") % ("%02d:%02d" % [t / 60, t % 60]),
		tr("HUD_DIFFICULTY") % summary.difficulty]
	if Journey.on():
		facts.append(tr("RUN_STAGE") % (int(summary.get("stage", 0)) + 1))
		facts.append(tr("RUN_PLANETS") % int(summary.get("planets", 0)))
	var options := RunOptions.text_of(summary.get("options", {}))
	if options != "":
		facts.append(options)
	for fact: Variant in summary.get("facts", []):
		var said := _line(fact)  # a key, or [key, value, ...]
		facts.append(said.text)
		said.free()
	_facts.text = " · ".join(facts).to_upper()
	Modal.clear(cards)
	_counting.clear()
	_most.clear()
	_crowded = (summary.players as Array).size() > ROOMY_CARDS
	if (summary.players as Array).size() > 1:
		for stat: String in RACED:
			_most[stat] = (summary.players as Array).map(func(e: Dictionary) -> int: return int(e[stat])).max()
	for entry: Dictionary in summary.players:
		cards.add_child(_card(entry, entry.name == local_name))
	Modal.clear(_team_lines)
	for line: Variant in summary.lines:
		var label := _line(line)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_team_lines.add_child(label)
	_team_lines.add_child(UnlockList.new())
	again_button.disabled = false
	lobby_button.disabled = false
	_status.text = ""
	_total = 0
	_scroll.scroll_vertical = 0
	_shown_for = 0.0
	visible = true
	_revealing = true
	_reveal()
	Hooks.emit("summary.shown", {"screen": self, "summary": summary, "box": _team_lines, "cards": cards,
		"footer": _footer})


## Who has asked for the next run, and the seconds until it starts anyway.
func set_votes(ready_count: int, total: int, time_left: float) -> void:
	_ready_count = ready_count
	_total = total
	_time_left = time_left
	_show_status()


func pad_focus() -> Control:
	return again_button


func _process(delta: float) -> void:
	if visible:
		# Focus, and with it a gamepad, only for a pad in use and only after a moment.
		_shown_for += MatchClock.real_delta(delta)
		var mode := Control.FOCUS_ALL if Gamepad.active and _shown_for >= PAD_ARM else Control.FOCUS_NONE
		for b: Button in [again_button, lobby_button, menu_button]:
			b.focus_mode = mode
		if _revealing:
			_reveal()
	if visible and _total > 0:
		_time_left = maxf(_time_left - delta, 0.0)
		_show_status()


## Where the opening of the screen stands after _shown_for seconds.
func _reveal() -> void:
	var still: bool = not Settings.values.menu_motion
	var at := INF if still else _shown_for
	_title.modulate.a = clampf(at / FADE, 0.0, 1.0)
	_facts.modulate.a = clampf((at - 0.15) / FADE, 0.0, 1.0)
	var shown := cards.get_children()
	for i in shown.size():
		(shown[i] as Control).modulate.a = clampf((at - CARDS_FROM - i * CARD_STEP) / FADE, 0.0, 1.0)
	var counted := ease(clampf((at - CARDS_FROM) / COUNT_TIME, 0.0, 1.0), 0.4)
	for pair: Array in _counting:
		(pair[0] as Label).text = str(roundi(int(pair[1]) * counted))
	_team_lines.modulate.a = clampf((at - CARDS_FROM - shown.size() * CARD_STEP) / FADE, 0.0, 1.0)
	_revealing = at < CARDS_FROM + COUNT_TIME + shown.size() * CARD_STEP + FADE


func _disable_votes() -> void:
	again_button.disabled = true
	lobby_button.disabled = true


func _show_status() -> void:
	var text := (tr("RUN_VOTES") % [_ready_count, _total, ceili(_time_left)]).to_upper()
	# Too long for one line: the count on the first, the time until the next run on the second.
	var font := _status.get_theme_font("font")
	var two := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, STATUS_SIZE).x > _status.size.x
	_status.add_theme_font_size_override("font_size", STATUS_TWO_SIZE if two else STATUS_SIZE)
	_status.text = text.replace(" · ", "\n") if two else text


func _fit_buttons() -> void:
	for b: Button in [again_button, lobby_button, menu_button]:
		b.custom_minimum_size.x = BUTTON_NARROW if size.x < NARROW else BUTTON_WIDE


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.custom_minimum_size = Vector2(BUTTON_WIDE, 44)
	# A player who dies holding jump must not press a button with it.
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _card(entry: Dictionary, own: bool) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	card.add_theme_stylebox_override("panel",
		InkBox.make(UiStyle.raised, Vector2(CARD_PADDING, CARD_PADDING), Vector2(6, 6), cards.get_child_count() + 31))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)

	var name_label := HudStyle.caption(26, UiStyle.spirit if own else UiStyle.bone)
	name_label.text = str(entry.name).to_upper()
	name_label.clip_text = true
	box.add_child(name_label)
	var team: TeamDef = Content.teams.get(entry.get("team", ""))
	if team:
		var of_team := HudStyle.caption(19, TeamLook.color_of(team))
		of_team.name = "Team"
		of_team.text = ("%s %s" % [TeamLook.sign_of(team), tr(team.name_key)]).to_upper()
		of_team.clip_text = true
		box.add_child(of_team)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", -5 if _crowded else -6)
	box.add_child(grid)
	for row: Array in [["RUN_KILLS", "kills"], ["RUN_DAMAGE", "damage"], ["RUN_TAKEN", "taken"],
			["RUN_DEATHS", "deaths"], ["RUN_PICKED", "picked"]]:
		var key := HudStyle.label(15, 400, UiStyle.dim)
		key.text = tr(row[0])
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(key)
		var best_of_all: bool = row[1] in _most and int(entry[row[1]]) == _most[row[1]] and _most[row[1]] > 0
		var value := HudStyle.caption(18 if _crowded else 23, UiStyle.gold if best_of_all else UiStyle.bone)
		value.text = str(entry[row[1]])
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
		_counting.append([value, int(entry[row[1]])])

	var best: Array = entry.best
	if not best.is_empty() and Content.items.has(best[0]):
		var def: ItemDef = Content.items[best[0]]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		row.add_child(HudWidgets.ItemIcon.new(def, 1, HudWidgets.ItemIcon.SMALL))
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", -4)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var item_name := HudStyle.caption(19, Content.rarity_color(def.rarity))
		item_name.text = Describe.label(def.name_key, def.id).to_upper()
		item_name.clip_text = true
		text.add_child(item_name)
		var dealt := HudStyle.label(14, 400, UiStyle.dim)
		dealt.text = tr("RUN_BEST_DAMAGE") % best[1]
		dealt.clip_text = true
		text.add_child(dealt)

	var items: Array = entry["items"]
	if not items.is_empty():
		box.add_child(_icons(items, entry.more_items))

	var killer: Array = entry.killer
	if not killer.is_empty():
		var enemy: EnemyDef = Content.enemies.get(killer[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		row.add_child(_section("RUN_KILLER"))
		var who := HudStyle.caption(19, UiStyle.blood)
		var elite: EliteDef = Content.elites.get(killer[2]) if killer.size() > 2 else null
		who.text = (Describe.enemy_name(enemy, elite) if enemy else str(killer[0])).to_upper()
		who.clip_text = true
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		if not killer[1].is_empty():
			box.add_child(_icons(killer[1], 0))
		if elite:
			box.add_child(_line(_item_names(killer[1])))

	var money: Dictionary = entry.get("currencies", {})
	for id: String in money:
		var currency: CurrencyDef = Content.currencies.get(id)
		if currency:
			var label := _line(["RUN_CURRENCY", tr(currency.name_key), int(money[id])])
			label.add_theme_color_override("font_color", currency.color)
			box.add_child(label)

	for line: Variant in entry.lines:
		box.add_child(_line(line))
	return card


## "Ember heart, Armor plate ×2": an elite killer's items spelled out.
func _item_names(items: Array) -> String:
	var names: PackedStringArray = []
	for entry: Array in items:
		var def: ItemDef = Content.items.get(entry[0])
		var text := Describe.label(def.name_key, def.id) if def else str(entry[0])
		names.append(text + (" ×%d" % entry[1] if entry[1] > 1 else ""))
	return ", ".join(names)


func _section(key: String) -> Label:
	var l := HudStyle.caption(16, UiStyle.dim)
	l.text = tr(key).to_upper()
	return l


## [[item id, count]] as the HUD's icons, `more` kinds left out written after them.
func _icons(items: Array, more: int) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", ICON_GAP)
	flow.add_theme_constant_override("v_separation", ICON_GAP)
	for item: Array in items:
		var icon := HudWidgets.ItemIcon.new(Content.items.get(item[0]), item[1],
			HudWidgets.ItemIcon.SMALL)
		flow.add_child(icon)
	if more > 0:
		var rest := HudStyle.caption(20, UiStyle.dim)
		rest.text = "+%d" % more
		flow.add_child(rest)
	return flow


## A mod's line: a text or translation key, or [key, values...].
func _line(line: Variant) -> Label:
	var text := tr(line) if line is String else tr(line[0]).format(line.slice(1))
	var l := HudStyle.label(14, 400, UiStyle.bone)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = CARD_WIDTH - CARD_PADDING * 2
	return l
