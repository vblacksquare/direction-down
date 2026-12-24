class_name ModePicker
extends Modal
## What to play, over the lobby: the tabs "story" and "trials" and a card with a picture for every mode of the tab
## shown. Turning the tabs only looks; pressing a card chooses it and closes the page. Everybody may look, only the
## host chooses. It shows what show_settings() is told and asks for a change with `mode_chosen`.

signal mode_chosen(mode_id: String)
signal closed

## Narrower than this the cards stand in one column.
const TWO_COLUMNS := 560.0
## What of the canvas is not a card's picture: the page's title and buttons, the tabs, the card's words.
const AROUND_PICTURE := 430.0
const LEAST_PICTURE := 80.0

## Tab (GameModeDef.TABS) -> its card; empty unless more than one tab has a mode.
var tab_cards: Dictionary = {}
## GameModeDef id -> its card; only those of the tab shown are visible.
var mode_cards: Dictionary = {}
## The tab shown.
var tab := ""

var _guest: Label
var _grid: GridContainer
var _close: Button
var _chosen := ""


func _ready() -> void:
	build("LOBBY_MODE_TITLE", 720.0, false)
	var tabs: Array = Array(GameModeDef.TABS).filter(func(t: String) -> bool: return not GameModeDef.of_tab(t).is_empty())
	if tabs.size() > 1:
		var row := HBoxContainer.new()
		row.name = "Tabs"
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		for t: String in tabs:
			var card := ChoiceCard.make(tr("LOBBY_TAB_" + t.to_upper()), "", UiStyle.spirit, "", "", true)
			card.name = "Tab_" + t
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.pressed.connect(open_tab.bind(t))
			row.add_child(card)
			tab_cards[t] = card
	_guest = add_text(tr("LOBBY_HOST_ONLY"), UiStyle.text_dim)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Always room for the bar: a picture is lower on a narrower card, so a bar that comes and goes would chase itself.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	body.add_child(scroll)
	# Room for the glow round the chosen card.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "top", "right", "bottom"]:
		room.add_theme_constant_override("margin_" + side, 6)
	scroll.add_child(room)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	room.add_child(_grid)
	for t: String in tabs:
		for mode: GameModeDef in GameModeDef.of_tab(t):
			var card := ModeCard.make()
			card.name = "Mode_" + mode.id
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.size_flags_vertical = Control.SIZE_FILL
			card.show_mode(mode)
			card.pressed.connect(_choose.bind(mode.id))
			_grid.add_child(card)
			mode_cards[mode.id] = card
	_close = add_button("LOBBY_MODE_CLOSE", close)
	resized.connect(_arrange)


func pad_focus() -> Control:
	var card: ModeCard = mode_cards.get(_chosen)
	if card == null or not card.visible:
		for other: ModeCard in mode_cards.values():
			if other.visible:
				card = other
				break
	return card if card and not card.disabled else _close


## Where keyboard focus starts, too.
func focus_first() -> void:
	pad_focus().grab_focus()


## Gamepad LB and RB: the other tab.
func pad_tab(step: int) -> void:
	if tab_cards.is_empty():
		return
	var tabs: Array = tab_cards.keys()
	open_tab(tabs[posmod(tabs.find(tab) + step, tabs.size())])
	(tab_cards[tab] as Button).grab_focus()


## `mode_id`: the mode that is chosen, whose tab opens first; `host`: whether this player may choose another.
func show_settings(mode_id: String, host: bool) -> void:
	_chosen = mode_id
	_guest.visible = not host
	for id: String in mode_cards:
		var card: ModeCard = mode_cards[id]
		card.chosen = id == mode_id
		card.corner = tr("LOBBY_MODE_CHOSEN") if card.chosen else ""
		card.disabled = not host
	if tab == "":
		var mode: GameModeDef = Content.modes.get(mode_id)
		open_tab(mode.tab if mode else GameModeDef.STORY)


func open_tab(wanted: String) -> void:
	tab = wanted
	for t: String in tab_cards:
		(tab_cards[t] as ChoiceCard).chosen = t == tab
	for id: String in mode_cards:
		(mode_cards[id] as ModeCard).visible = (Content.modes[id] as GameModeDef).tab == tab
	_arrange()


func close() -> void:
	closed.emit()
	queue_free()


## One card takes the whole width, more stand two in a row where there is room.
func _arrange() -> void:
	var shown := mode_cards.values().filter(func(c: ModeCard) -> bool: return c.visible).size()
	_grid.columns = 2 if shown > 1 and size.x - 80.0 >= TWO_COLUMNS else 1
	# The whole card is seen at once: a single one would otherwise be a picture without its name.
	var rows := ceili(float(maxi(shown, 1)) / _grid.columns)
	for card: ModeCard in mode_cards.values():
		card.picture_cap = maxf((size.y - AROUND_PICTURE) / (1.0 if rows < 2 else 1.6), LEAST_PICTURE)


func _choose(id: String) -> void:
	if id != _chosen:
		mode_chosen.emit(id)
	close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
