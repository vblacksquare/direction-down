class_name RunSummaryScreen
extends Control
## The end of a run, over the whole screen: result, time and difficulty, a card per player with what they
## did, and the choice between another run and the menu. Shows what RunStats.summary sends; all numbers and
## the countdown come from the server.
##
## Cards sit side by side (four fit the smallest canvas, 1152 x 648), more wrap and the page scrolls. With one or two
## players each card takes the room there is (RunStats.FEW_PLAYERS): the numbers, what did the damage and every item,
## each with its tip.

signal restart_pressed
signal lobby_pressed
signal menu_pressed

const CARD_WIDTH := 268
const CARD_PADDING := 12
const GAP := 10
## Between two cards of one row: four of them and the scroll bar fit the smallest canvas, or the fourth would drop into
## a row of its own the moment the cards grow too long.
const CARDS_APART := 8
const MARGIN := 20
## The buttons under the card, and how wide they are on a screen narrower than NARROW: the votes keep their room.
const BUTTON_WIDE := 190.0
const BUTTON_NARROW := 150.0
const NARROW := 900.0
## The votes' line, and smaller when it takes two: then both stand within the buttons' height.
const STATUS_SIZE := 22
const STATUS_TWO_SIZE := 17
const ICON_GAP := 5
## The widest a card of one or two players gets, and the least widths of its three parts: they wrap when short of room.
const ONE_WIDE := 1100.0
const TWO_WIDE := 620.0
const ABOUT_WIDE := 230.0
const DAMAGE_WIDE := 264.0
const ITEMS_WIDE := 290.0
const SOURCE_ICON := 30.0
## Kept free beside the cards for the scroll bar.
const SCROLL_ROOM := 14.0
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

## Which of the profile's bests this run has set (Profile.records_of), for the marks of one or two players.
var records: Array[String] = []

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
## One or two players: see _wide_card.
var _few := false
## [bar, share]: the bars of damage, which grow as the numbers count.
var _bars: Array = []
var _marked: HFlowContainer
var _tip: HoverTip
var _icons_to_point: Array[Control] = []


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
	# The same facts piece by piece, when one of them is a record to mark.
	_marked = HFlowContainer.new()
	_marked.alignment = FlowContainer.ALIGNMENT_CENTER
	_marked.add_theme_constant_override("h_separation", 18)
	_marked.visible = false
	column.add_child(_marked)
	column.add_child(UiTheme.rule())

	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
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
	cards.add_theme_constant_override("h_separation", CARDS_APART)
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
	_tip = HoverTip.new()
	add_child(_tip)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _tip.point({}, Rect2()))
	resized.connect(_fit_buttons)
	resized.connect(_fit_cards)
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


## What the title says of a chapter of the story that this run has finished, "" for any other run.
static func finished_chapter(summary: Dictionary) -> String:
	var mode: GameModeDef = Content.modes.get(str(summary.get("mode", "")))
	var planet: PlanetDef = Content.planets.get(str((summary.get("ending", {}) as Dictionary).get("planet", "")))
	if not summary.get("won", false) or mode == null or mode.tab != "story" or planet == null or not planet.journey_end:
		return ""
	return Describe.t("RUN_CHAPTER_WON") % Describe.t(mode.name_key)


## `local_name` marks this player's own card.
func show_summary(summary: Dictionary, local_name: String = "") -> void:
	_summary = summary
	_local_name = local_name
	# A mode or a mod may say it otherwise ("run.summary").
	var title := str(summary.get("title", ""))
	_title.text = tr(title if title != "" else ("RUN_WON" if summary.won else "RUN_LOST")).to_upper()
	# Won where the journey is over: it is the chapter that is finished, not a planet.
	var chapter := finished_chapter(summary)
	if title == "" and chapter != "":
		_title.text = chapter.to_upper()
	_title.add_theme_color_override("font_color", UiStyle.spirit if summary.won else UiStyle.blood)
	# One team of several has won: everybody reads which.
	var winner: TeamDef = Content.teams.get(summary.get("winner_team", ""))
	if winner and title == "":
		_title.text = (tr("RUN_TEAM_WON") % tr(winner.name_key)).to_upper()
		_title.add_theme_color_override("font_color", TeamLook.color_of(winner))
	var t := int(summary.time)
	var facts: PackedStringArray = [tr("RUN_TIME") % ("%02d:%02d" % [t / 60, t % 60]),
		tr("HUD_DIFFICULTY") % summary.difficulty]
	# Which of them the profile counts as bests: index in `facts` -> true.
	var marks := {0: "longest_run" in records or (summary.won and "fastest_win" in records),
		1: "highest_difficulty" in records}
	if Journey.on():
		var place := Journey.place_of(int(summary.get("stage", 0)), null,
			str((summary.get("ending", {}) as Dictionary).get("planet", "")))
		if place.x > 0:
			facts.append(tr("RUN_ROUND") % (place.x + 1))
		facts.append(tr("RUN_STAGE") % (place.y + 1))
		marks[facts.size()] = "most_planets" in records
		facts.append(tr("RUN_PLANETS") % int(summary.get("planets", 0)))
	var options := RunOptions.text_of(summary.get("options", {}))
	if options != "":
		facts.append(options)
	for fact: Variant in summary.get("facts", []):
		var said := _line(fact)  # a key, or [key, value, ...]
		facts.append(said.text)
		said.free()
	_facts.text = " · ".join(facts).to_upper()
	_few = (summary.players as Array).size() <= RunStats.FEW_PLAYERS and not (summary.players as Array).is_empty()
	_mark_records(facts, marks)
	_tip.point({}, Rect2())
	_icons_to_point.clear()
	Modal.clear(cards)
	_counting.clear()
	_bars.clear()
	_most.clear()
	_crowded = (summary.players as Array).size() > ROOMY_CARDS
	if (summary.players as Array).size() > 1:
		for stat: String in RACED:
			_most[stat] = (summary.players as Array).map(func(e: Dictionary) -> int: return int(e[stat])).max()
	for entry: Dictionary in summary.players:
		cards.add_child(_wide_card(entry, entry.name == local_name) if _few else _card(entry, entry.name == local_name))
	_fit_cards()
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
		for icon: Control in _icons_to_point:
			icon.focus_mode = mode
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
	_marked.modulate.a = _facts.modulate.a
	var shown := cards.get_children()
	for i in shown.size():
		(shown[i] as Control).modulate.a = clampf((at - CARDS_FROM - i * CARD_STEP) / FADE, 0.0, 1.0)
	var counted := ease(clampf((at - CARDS_FROM) / COUNT_TIME, 0.0, 1.0), 0.4)
	for pair: Array in _counting:
		(pair[0] as Label).text = str(roundi(int(pair[1]) * counted))
	for pair: Array in _bars:
		(pair[0] as HudWidgets.ThinBar).set_ratio(float(pair[1]) * counted)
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
	var card := _slab_for(CARD_WIDTH)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)
	_add_name_and_numbers(box, entry, own)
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
	_add_end_of(box, entry, CARD_WIDTH - CARD_PADDING * 2)
	return card


## The card of one or two players: who they were and their numbers, what did the damage, every item.
func _wide_card(entry: Dictionary, own: bool) -> Control:
	var card := _slab_for(ABOUT_WIDE)
	var parts := HFlowContainer.new()
	parts.add_theme_constant_override("h_separation", GAP * 2)
	parts.add_theme_constant_override("v_separation", GAP)
	card.add_child(parts)

	var about := VBoxContainer.new()
	about.name = "About"
	about.add_theme_constant_override("separation", 2)
	about.custom_minimum_size.x = ABOUT_WIDE
	parts.add_child(about)
	_add_name_and_numbers(about, entry, own)
	_add_end_of(about, entry, ABOUT_WIDE)

	var sources: Array = entry.get("sources", [])
	if not sources.is_empty():
		var damage := VBoxContainer.new()
		damage.name = "Damage"
		damage.add_theme_constant_override("separation", 4)
		damage.custom_minimum_size.x = DAMAGE_WIDE
		damage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parts.add_child(damage)
		damage.add_child(_section("RUN_SOURCES"))
		for source: Array in sources:
			damage.add_child(_source_row(source, float(entry.damage), entry["items"]))

	var items: Array = entry["items"]
	if not items.is_empty():
		var held := VBoxContainer.new()
		held.name = "Items"
		held.add_theme_constant_override("separation", 4)
		held.custom_minimum_size.x = ITEMS_WIDE
		held.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		held.size_flags_stretch_ratio = 1.5
		parts.add_child(held)
		held.add_child(_section("SHEET_ITEMS"))
		var flow := HFlowContainer.new()
		# A pixel closer than elsewhere: two cards at 1152 wide then hold 13 to a row, and nothing scrolls.
		flow.add_theme_constant_override("h_separation", ICON_GAP - 1)
		flow.add_theme_constant_override("v_separation", ICON_GAP - 1)
		held.add_child(flow)
		var side := HudWidgets.ItemIcon.SIDE if _summary.players.size() == 1 else HudWidgets.ItemIcon.SMALL
		for item: Array in _by_rarity(items):
			var def: ItemDef = Content.items.get(item[0])
			var icon := HudWidgets.ItemIcon.new(def, item[1], side)
			flow.add_child(icon)
			if def:
				_point_at(icon, func() -> Dictionary: return HoverTip.of_item(def, int(item[1])))
		if int(entry.more_items) > 0:
			var rest := HudStyle.caption(20, UiStyle.dim)
			rest.text = "+%d" % entry.more_items
			flow.add_child(rest)
	return card


## One source of damage: its icon, name and share, and a bar of the share. A hero's own attack or skill is told as the
## ability it is.
func _source_row(source: Array, total: float, items: Array) -> Control:
	var def: ItemDef = Content.items.get(source[0])
	var ability: AbilityDef = Content.abilities.get(def.ability) if def and def.hidden else null
	var share := clampf(float(source[1]) / maxf(total, 1.0), 0.0, 1.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon := HudWidgets.ItemIcon.new(def, 1, SOURCE_ICON)
	var called := Describe.label(def.name_key, def.id) if def else str(source[0])
	var color := Content.rarity_color(def.rarity) if def else UiStyle.bone
	if ability:
		icon.tex = HudStyle.icon(ability.mod_id, ability.id)
		icon.color = UiStyle.spirit
		icon.mark = ""
		called = Describe.label(ability.name_key, ability.id)
		color = UiStyle.bone
	row.add_child(icon)
	var held := 1
	for item: Array in items:
		if item[0] == source[0]:
			held = int(item[1])
	if ability:
		_point_at(icon, func() -> Dictionary: return HoverTip.of_ability(ability, {source[0]: 1}, {}, {}, "", false))
	elif def:
		_point_at(icon, func() -> Dictionary: return HoverTip.of_item(def, held))
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var line := HBoxContainer.new()
	text.add_child(line)
	var name_label := HudStyle.caption(17, color)
	name_label.text = called.to_upper()
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	var percent := HudStyle.caption(17)
	percent.text = "%d%%" % roundi(share * 100.0) if share >= 0.01 else "<1%"
	line.add_child(percent)
	var bar := HudWidgets.ThinBar.new(color if not ability else UiStyle.spirit, 6)
	text.add_child(bar)
	_bars.append([bar, share])
	return row


## [[item id, count]] the rarest first, as the character sheet lists them.
func _by_rarity(items: Array) -> Array:
	var out: Array = []
	var rarities := Content.rarities.keys()
	rarities.reverse()
	for rarity: String in rarities:
		out.append_array(items.filter(func(item: Array) -> bool:
			return Content.items.has(item[0]) and Content.items[item[0]].rarity == rarity))
	out.append_array(items.filter(func(item: Array) -> bool: return item not in out))
	return out


## Tells of `on` under the cursor, and while a gamepad stands on it.
func _point_at(on: Control, tip: Callable) -> void:
	on.mouse_filter = Control.MOUSE_FILTER_PASS
	on.mouse_entered.connect(func() -> void: _tip.point(tip.call(), on.get_global_rect()))
	on.mouse_exited.connect(func() -> void: _tip.point({}, Rect2()))
	on.set_meta(PadNav.TIP, tip)
	_icons_to_point.append(on)


func _slab_for(width: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(width, 0)
	card.add_theme_stylebox_override("panel",
		InkBox.make(UiStyle.raised, Vector2(CARD_PADDING, CARD_PADDING), Vector2(6, 6), cards.get_child_count() + 31))
	return card


## The cards of one or two players share the width of the page.
func _fit_cards() -> void:
	if not _few or cards == null:
		return
	var count := cards.get_child_count()
	var page := (size.x if size.x > 0.0 else get_viewport_rect().size.x) - MARGIN * 2 - SCROLL_ROOM
	var wide := floorf(minf((page - CARDS_APART * (count - 1)) / maxi(count, 1), ONE_WIDE if count == 1 else TWO_WIDE))
	# Too narrow for the numbers and the damage side by side (large text, a small window): one card under the other.
	if count == 2 and wide < ABOUT_WIDE + DAMAGE_WIDE + GAP * 2 + CARD_PADDING * 2:
		wide = floorf(minf(page, ONE_WIDE))
	for card: Control in cards.get_children():
		card.custom_minimum_size.x = wide


## The facts piece by piece, with a small word at those that are records; the plain line when none is.
func _mark_records(facts: PackedStringArray, marks: Dictionary) -> void:
	Modal.clear(_marked)
	var any := _few and ("best_run" in records or true in marks.values())
	_marked.visible = any
	_facts.visible = not any
	if not any:
		return
	for i in facts.size():
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 6)
		var best: bool = marks.get(i, false)
		var said := HudStyle.caption(20, UiStyle.gold if best else UiStyle.dim)
		said.text = facts[i].to_upper()
		one.add_child(said)
		if best:
			var word := HudStyle.caption(14, UiStyle.gold)
			word.text = tr("RUN_RECORD")
			word.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			one.add_child(word)
		_marked.add_child(one)
	if "best_run" in records:
		var word := HudStyle.caption(20, UiStyle.gold)
		word.text = tr("RUN_BEST_RUN")
		_marked.add_child(word)


func _add_name_and_numbers(box: VBoxContainer, entry: Dictionary, own: bool) -> void:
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

	var hero: CharacterDef = Content.characters.get(entry.get("character", ""))
	if hero:
		var of_hero := HudStyle.caption(19, hero.color)
		of_hero.name = "Hero"
		of_hero.text = Describe.label(hero.name_key, hero.id).to_upper()
		of_hero.clip_text = true
		of_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var portrait := HudStyle.portrait(hero, 26.0 if _crowded else 40.0)
		if portrait:
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 8)
			line.add_child(portrait)
			line.add_child(of_hero)
			box.add_child(line)
		else:
			box.add_child(of_hero)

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


## What ends a card: who killed, what was carried out, the lines of mods. `width`: the card's, inside its padding.
func _add_end_of(box: VBoxContainer, entry: Dictionary, width: float) -> void:
	var killer: Array = entry.killer
	if not killer.is_empty():
		var enemy: EnemyDef = Content.enemies.get(killer[0])
		# The name goes under its caption when they do not fit side by side.
		var row := HFlowContainer.new()
		row.name = "Killer"
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", -4)
		box.add_child(row)
		row.add_child(_section("RUN_KILLER"))
		var who := HudStyle.caption(19, UiStyle.blood)
		var elite: EliteDef = Content.elites.get(killer[2]) if killer.size() > 2 else null
		who.text = (Describe.enemy_name(enemy, elite) if enemy else str(killer[0])).to_upper()
		row.add_child(who)
		if who.get_combined_minimum_size().x > width:
			who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			who.custom_minimum_size.x = width
		if not killer[1].is_empty():
			box.add_child(_icons(killer[1], 0))
		if elite:
			box.add_child(_line(_item_names(killer[1]), width))

	var money: Dictionary = entry.get("currencies", {})
	for id: String in money:
		var currency: CurrencyDef = Content.currencies.get(id)
		if currency:
			var label := _line(["RUN_CURRENCY", tr(currency.name_key), int(money[id])], width)
			label.add_theme_color_override("font_color", currency.color)
			box.add_child(label)

	for line: Variant in entry.lines:
		box.add_child(_line(line, width))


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
func _line(line: Variant, width: float = CARD_WIDTH - CARD_PADDING * 2) -> Label:
	var text := tr(line) if line is String else tr(line[0]).format(line.slice(1))
	var l := HudStyle.label(14, 400, UiStyle.bone)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l
