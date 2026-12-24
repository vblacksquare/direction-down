class_name LobbyScreen
extends Control
## The lobby: the players on the left with the address for friends, the hero in the middle, on the right a card of the
## lobby's settings and one of the server's mods, the ready button at the bottom. Shows the state the server sends and
## reports what the player does; Main carries it to the Lobby node.

signal ready_toggled(ready: bool)
signal character_chosen(character: String)
signal settings_changed(values: Dictionary)
signal team_chosen(team: String)
signal leave_requested
signal chat_requested

const MARGIN := 40.0
const LIST_WIDTH := 290.0
const INFO_WIDTH := 330.0
const READY_WIDTH := 300.0
## A canvas narrower than this (a small window, a large interface) has smaller margins and a narrower right side, so
## that the ready button stays between the two.
const NARROW := 1000.0
## Narrower still: both sides give up some width of their own.
const TIGHT := 860.0
## The least height of a canvas with room for the large title and every address.
const LOW := 560.0
const PLAYER_STEP := 1
const ENEMY_STEP := 25

## Set before the screen enters the tree: the server's mods ([{id, name, version, side}]) and the addresses
## friends can use.
var server_mods: Array = []
var addresses: PackedStringArray = []

var stage: MenuStage
var select: CharacterSelect
var ready_button: Button
var character_button: Button
var leave_button: Button
var friendly_fire: CheckButton
## Tab (GameModeDef.TABS) -> its card; empty unless both tabs have a mode.
var tab_cards: Dictionary = {}
## GameModeDef id -> its card; only those of the tab shown are visible.
var mode_cards: Dictionary = {}
## "mod.setting" -> func(value) that shows it, of the rows of the chosen mode's options.
var option_rows: Dictionary = {}
## DifficultyDef id -> its card; empty if there is only one.
var difficulty_cards: Dictionary = {}
## Opens the picker of run modifiers; hidden in a mode that takes none.
var modifiers_button: Button
## The picker, while it is open.
var modifier_picker: ModifierPicker
## Opens the picker of the packs of cards; null where there is nothing to choose.
var packs_button: Button
## The picker, while it is open.
var pack_picker: PackPicker
## "max_players" / "max_enemies" -> [minus, value label, plus].
var steppers: Dictionary = {}

var _page: Control
var _players: VBoxContainer
var _mods: VBoxContainer
var _host_note: Label
var _status: Label
var _settings: Dictionary = {}
## Tab -> the mode last shown on it: going back to a tab goes back to it.
var _last_mode: Dictionary = {}
## The modifiers' button and the names of those chosen, hidden in a mode that takes none.
var _modifiers: VBoxContainer
var _modifier_names: Label
## The packs left out of the run.
var _pack_names: Label
## The options of the chosen mode, under the mode cards; what they were built for, and the settings they show.
var _options: VBoxContainer
var _teams: VBoxContainer
var _options_for := ""
var _options_revision := -1
var _own_ready := false
var _own_character := ""
var _countdown := 0.0
var _waiting := ""
## The character to go back to if the selection is left without a choice.
var _before := ""
var _edits := false
var _slab: InkPanel
var _column: VBoxContainer
var _side: ScrollContainer
var _bottom: VBoxContainer


func _init() -> void:
	add_to_group(PadNav.GROUP)


func pad_focus() -> Control:
	return ready_button


## Gamepad LB and RB: the host's other tab.
func pad_tab(step: int) -> void:
	if select or not _edits or tab_cards.is_empty():
		return
	var tabs: Array = tab_cards.keys()
	var mode: GameModeDef = Content.modes.get(_settings.get("mode"))
	var next: String = tabs[posmod(tabs.find(mode.tab if mode else GameModeDef.STORY) + step, tabs.size())]
	_open_tab(next)
	(tab_cards[next] as Button).grab_focus()


## Gamepad B: to "Leave", and only from there out of the lobby.
func pad_back() -> void:
	if get_viewport().gui_get_focus_owner() == leave_button:
		leave_button.pressed.emit()
	else:
		leave_button.grab_focus()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage = MenuStage.new()
	add_child(stage)
	stage.set_shift(0.0, true)
	_page = Control.new()
	_page.name = "Page"
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_players()
	_build_server()
	_build_bottom()
	resized.connect(_arrange)
	_arrange()
	Hooks.on("unlocks.changed", _on_unlocks_changed)
	Hooks.emit("lobby.ready", {"screen": self, "box": _mods.get_parent()})


## The addresses to give to friends: where this client connected, or, if that is this very computer, its
## addresses in the local network.
static func friend_addresses(connected: String, local: PackedStringArray) -> PackedStringArray:
	var host := connected.get_slice(":", 0)
	var port := int(connected.get_slice(":", 1)) if ":" in connected else Net.DEFAULT_PORT
	if host != "127.0.0.1" and host != "localhost":
		return PackedStringArray(["%s:%d" % [host, port]])
	var private: PackedStringArray = []
	var other: PackedStringArray = []
	for ip in local:
		if ":" in ip or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		var is_private := ip.begins_with("192.168.") or ip.begins_with("10.") \
			or (ip.begins_with("172.") and int(ip.get_slice(".", 1)) >= 16 and int(ip.get_slice(".", 1)) <= 31)
		(private if is_private else other).append("%s:%d" % [ip, port])
	return private if not private.is_empty() else other


## `state` as Lobby sends it, `own_peer` marks this player's row.
func show_state(state: Dictionary, own_peer: int) -> void:
	var host := false
	var ready_count := 0
	Modal.clear(_players)
	for row: Array in state.members:
		var own: bool = row[0] == own_peer
		if own:
			host = row[4]
			_own_ready = row[3]
			_own_character = row[2]
		if row[3]:
			ready_count += 1
		_players.add_child(_player_row(row, own))
	ready_button.text = tr("LOBBY_UNREADY" if _own_ready else "LOBBY_READY").to_upper()
	ready_button.disabled = false
	_settings = state.settings
	# A saved run keeps the settings it was begun with.
	var resumed: bool = state.get("resumed", false)
	var edits := host and not resumed
	_edits = edits
	var mode: GameModeDef = Content.modes.get(_settings.get("mode"))
	# A mode that says itself whether players hurt each other: the switch shows its word.
	var said: Variant = mode.friendly_fire if mode else null
	friendly_fire.set_pressed_no_signal(_settings.friendly_fire if said == null else bool(said))
	friendly_fire.disabled = not edits or said != null
	_show_modes(edits)
	_show_teams(state.members, own_peer)
	_show_mode_options(edits)
	_show_options(edits)
	for key: String in steppers:
		(steppers[key][1] as Label).text = str(_settings[key])
		(steppers[key][0] as Button).disabled = not edits
		(steppers[key][2] as Button).disabled = not edits
	_host_note.text = tr("LOBBY_RESUMED" if resumed else "LOBBY_YOU_HOST" if host else "LOBBY_HOST_ONLY" if state.host_known
		else "LOBBY_SERVER_SET")
	_countdown = state.countdown
	_waiting = tr("LOBBY_WAITING") % [ready_count, state.members.size()]
	_show_status()
	# The server's list says who this player will play (a saved run gives everybody their own back).
	if select == null:
		stage.show_character(_own_character)


## The run may start while the selection is open: only a locked-in choice counts.
func _exit_tree() -> void:
	Hooks.off("unlocks.changed", _on_unlocks_changed)
	if select and not select.is_locked:
		Net.args["character"] = _before


func _process(delta: float) -> void:
	if _options_revision != ModSettings.revision:
		_options_revision = ModSettings.revision
		for key: String in option_rows:
			(option_rows[key] as Callable).call(ModSettings.value(key))
	if _countdown > 0.0:
		_countdown = maxf(_countdown - delta, 0.01)
		_show_status()


func _show_status() -> void:
	_status.text = (tr("LOBBY_STARTING") % ceili(_countdown) if _countdown > 0.0 else _waiting).to_upper()


# --- Character ---------------------------------------------------------------

## The character selection over the lobby; its lock is the choice.
func open_select() -> void:
	if select:
		return
	_before = Net.arg("character")
	_page.visible = false
	select = CharacterSelect.new()
	select.name = "Select"
	select.stage = stage
	add_child(select)
	stage.set_shift(MainMenu.SHIFT_SELECT)
	select.locked.connect(_close_select.bind(true))
	select.back_requested.connect(_close_select.bind(false))
	select.focus_first()


func _close_select(chosen: bool) -> void:
	if select == null:
		return
	select.queue_free()
	select = null
	_page.visible = true
	stage.set_shift(0.0)
	stage.face_camera(false)
	if chosen:
		character_chosen.emit(Net.arg("character"))
		stage.show_character(Net.arg("character"))
	else:
		Net.args["character"] = _before
		stage.show_character(_own_character if _own_character != "" else _before)


func _unhandled_input(event: InputEvent) -> void:
	if select and not select.is_locked and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_select(false)


# --- Layout ------------------------------------------------------------------

## The parts' places for the size of the canvas.
func _arrange() -> void:
	var narrow := size.x > 0.0 and size.x < NARROW
	var low := size.y > 0.0 and size.y < LOW
	var tight := size.x > 0.0 and size.x < TIGHT
	var margin := MARGIN * (0.6 if narrow else 1.0)
	var list_width := LIST_WIDTH - (60.0 if tight else 0.0)
	var info_width := INFO_WIDTH - (50.0 if tight else 40.0 if narrow else 0.0)
	# The players' card is as wide on the right of its column as on the left of it.
	_slab.offset_right = margin * 2.0 + list_width
	_column.offset_left = margin
	_column.offset_right = margin + list_width
	_column.offset_top = margin * (0.3 if low else 1.0)
	_column.offset_bottom = -margin * (0.3 if low else 1.0)
	# The scroll bar stands in the margin, against the edge of the screen.
	_side.offset_left = -margin - info_width - 4.0
	_side.offset_right = -6.0
	_side.offset_top = margin
	_side.offset_bottom = -margin
	(_side.get_child(0) as MarginContainer).add_theme_constant_override("margin_right", int(margin - 6.0 - 8.0))
	# The ready button between the two sides, in the middle of the screen where there is room.
	var left := _slab.offset_right
	var right := size.x - margin - info_width
	var wide := clampf(right - left - 16.0, 170.0, READY_WIDTH)
	var centre := clampf(size.x * 0.5, left + 8.0 + wide * 0.5, maxf(left + 8.0 + wide * 0.5, right - 8.0 - wide * 0.5))
	_bottom.offset_left = centre - size.x * 0.5 - wide * 0.5
	_bottom.offset_right = centre - size.x * 0.5 + wide * 0.5
	_bottom.offset_top = -margin
	_bottom.offset_bottom = -margin
	_status.custom_minimum_size.x = wide


func _build_players() -> void:
	_slab = InkPanel.make(Vector4.ZERO, Vector2.ZERO, 23, Vector4(40, 30, 0, 30))
	_slab.name = "Slab"
	_slab.rough = 4.0
	_page.add_child(_slab)
	_slab.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_column = VBoxContainer.new()
	var column := _column
	column.name = "Players"
	column.add_theme_constant_override("separation", 8)
	_page.add_child(column)
	# A low canvas (a large interface) keeps its height for the list of players.
	var low := get_viewport_rect().size.y < LOW
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.add_child(UiTheme.heading(tr("LOBBY_TITLE"), 30 if low else 46))
	column.add_child(UiTheme.rule())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_players = VBoxContainer.new()
	_players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players.add_theme_constant_override("separation", 6)
	scroll.add_child(_players)
	var address := _text("", 15, UiStyle.text_dim)
	address.text = tr("LOBBY_ADDRESS") if not addresses.is_empty() else tr("LOBBY_NO_ADDRESS")
	column.add_child(address)
	for line in addresses.slice(0, 1 if low else 3):
		# A read-only field: the address can be selected and copied.
		var field := LineEdit.new()
		field.editable = false
		field.text = line
		column.add_child(field)
	var row := HFlowContainer.new()  # one under the other where the column has no room for both
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	column.add_child(row)
	leave_button = _button("RUN_MENU", leave_requested.emit)
	leave_button.name = "Leave"
	row.add_child(leave_button)
	var settings := _button("MENU_SETTINGS", func() -> void: add_child(SettingsMenu.new()))
	settings.name = "Settings"
	row.add_child(settings)
	var talk := _button("LOBBY_CHAT", chat_requested.emit)
	talk.name = "Chat"
	talk.visible = ChatView.enabled()
	# A low canvas has no height to spare for a line of its own.
	(row if low else column).add_child(talk)
	if low:
		row.move_child(talk, 1)


## The right side: the card of the lobby's settings and under it the card of the server's mods, scrolled together.
func _build_server() -> void:
	_side = ScrollContainer.new()
	_side.name = "Server"
	_side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side.follow_focus = true
	_page.add_child(_side)
	_side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	var gap := MarginContainer.new()  # between the cards and the scroll bar
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.add_theme_constant_override("margin_left", 4)
	_side.add_child(gap)
	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", 14)
	gap.add_child(cards)
	var box := _card(cards, "Settings", "LOBBY_SETTINGS", 30)
	_host_note = _text("", 14, UiStyle.text_dim)
	box.add_child(_host_note)
	_build_modes(box)
	_teams = VBoxContainer.new()
	_teams.name = "Teams"
	_teams.visible = false
	box.add_child(_teams)
	_options = VBoxContainer.new()
	_options.name = "Options"
	_options.add_theme_constant_override("separation", 6)
	box.add_child(_options)
	_build_difficulty(box)
	_build_modifiers(box)
	_build_packs(box)
	box.add_child(UiTheme.rule())
	box.add_child(_stepper("max_players", "LOBBY_MAX_PLAYERS", PLAYER_STEP,
		MatchSettings.MIN_PLAYERS, MatchSettings.MAX_PLAYERS))
	box.add_child(_stepper("max_enemies", "LOBBY_MAX_ENEMIES", ENEMY_STEP, ENEMY_STEP, MatchSettings.MAX_ENEMIES))
	var fire := HBoxContainer.new()
	var fire_label := _text(tr("LOBBY_FRIENDLY_FIRE"), 16, UiStyle.text)
	fire_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fire.add_child(fire_label)
	friendly_fire = CheckButton.new()
	friendly_fire.disabled = true
	friendly_fire.toggled.connect(func(on: bool) -> void: settings_changed.emit({"friendly_fire": on}))
	fire.add_child(friendly_fire)
	box.add_child(fire)
	var mods_box := _card(cards, "Mods", "LOBBY_MODS", 22)
	_mods = VBoxContainer.new()
	_mods.add_theme_constant_override("separation", 4)
	mods_box.add_child(_mods)
	for mod: Dictionary in server_mods:
		_mods.add_child(_mod_row(mod))


## A card of the right side with its heading; returns the column in it.
func _card(cards: VBoxContainer, id: String, title: String, size_px: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = id
	panel.add_theme_stylebox_override("panel", InkBox.make(UiStyle.ink, Vector2(18, 16), Vector2.ZERO, 4))
	cards.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var heading := UiTheme.heading(tr(title), size_px)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(heading)
	box.add_child(UiTheme.rule())
	return box


## The tabs "story" and "trials" and, under them, a card for every mode of the tab.
func _build_modes(box: VBoxContainer) -> void:
	var tabs: Array = Array(GameModeDef.TABS).filter(func(tab: String) -> bool: return not GameModeDef.of_tab(tab).is_empty())
	if tabs.size() > 1:
		var row := HBoxContainer.new()
		row.name = "Tabs"
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		for tab: String in tabs:
			var card := ChoiceCard.make(tr("LOBBY_TAB_" + tab.to_upper()), "", UiStyle.spirit, "", "", true)
			card.name = "Tab_" + tab
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.disabled = true
			card.pressed.connect(_open_tab.bind(tab))
			row.add_child(card)
			tab_cards[tab] = card
	for tab: String in tabs:
		for mode: GameModeDef in GameModeDef.of_tab(tab):
			var desc := tr(mode.desc_key)
			var card := ChoiceCard.make(Describe.label(mode.name_key, mode.id), desc if desc != mode.desc_key else "",
				UiStyle.spirit)
			card.name = "Mode_" + mode.id
			card.disabled = true
			card.visible = tab == GameModeDef.STORY
			card.pressed.connect(func() -> void: settings_changed.emit({"mode": mode.id}))
			box.add_child(card)
			mode_cards[mode.id] = card


func _open_tab(tab: String) -> void:
	var mode: GameModeDef = Content.modes.get(_settings.get("mode"))
	if mode == null or mode.tab == tab:
		return
	var last: String = _last_mode.get(tab, (GameModeDef.of_tab(tab)[0] as GameModeDef).id)
	settings_changed.emit({"mode": last})


func _show_modes(host: bool) -> void:
	var id: String = _settings.get("mode", GameModeDef.STORY)
	var mode: GameModeDef = Content.modes.get(id)
	var tab := mode.tab if mode else GameModeDef.STORY
	_last_mode[tab] = id
	for other: String in tab_cards:
		var card: ChoiceCard = tab_cards[other]
		card.chosen = other == tab
		card.disabled = not host
	for other: String in mode_cards:
		var card: ChoiceCard = mode_cards[other]
		card.visible = (Content.modes[other] as GameModeDef).tab == tab
		card.chosen = other == id
		card.disabled = not host
	if _modifiers:
		_modifiers.visible = mode == null or mode.run_modifiers


## The settings the chosen mode puts on the card: the host changes them, the others see them.
func _show_mode_options(edits: bool) -> void:
	var mode: GameModeDef = Content.modes.get(_settings.get("mode"))
	var keys: Array = mode.options if mode else []
	var defs: Array = keys.map(func(key: String) -> ModSettingDef: return ModSettings.defs.get(key)).filter(
		func(def: ModSettingDef) -> bool: return def != null and def.server and def.type != "key")
	# Built anew only when it shows something else: a row under the player's hand stays.
	var wanted := str([defs.map(func(def: ModSettingDef) -> String: return def.key()), edits, ModSettings.hosting])
	_options.visible = not defs.is_empty()
	if wanted == _options_for:
		return
	_options_for = wanted
	Modal.clear(_options)
	option_rows.clear()
	for def: ModSettingDef in defs:
		var row := VBoxContainer.new()
		row.name = "Mod_%s_%s" % [def.mod_id, def.id]
		row.set_meta("wide", 0)
		row.set_meta("figure", 0)
		var title := _text(tr(def.name_key), 16, UiStyle.text)
		row.add_child(title)
		var line := HBoxContainer.new()
		line.name = "Line"
		line.set_meta("wide", 150)
		line.set_meta("figure", 44)
		row.add_child(line)
		var about := tr(def.desc_key)
		if about != def.desc_key:
			title.mouse_filter = Control.MOUSE_FILTER_STOP
			title.tooltip_text = about
		var key := def.key()
		option_rows[key] = ModSettingsRows.add_control(line, def, ModSettings.value(key),
			edits and ModSettings.may_change(def), func(v: Variant) -> void:
				ModSettings.set_value(key, v)
				Settings.save())
		var control := line.get_node("Value") as Control
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_options.add_child(row)


## A card for every difficulty, in its colour, with its sign and what it changes.
func _build_difficulty(box: VBoxContainer) -> void:
	var tiers := RunOptions.difficulties()
	if tiers.size() < 2:
		return
	box.add_child(_text(tr("LOBBY_DIFFICULTY"), 16, UiStyle.text))
	for def: DifficultyDef in tiers:
		var card := ChoiceCard.make(tr(def.name_key), tier_line(def), def.color, def.symbol, def.mod_id)
		card.name = "Difficulty_" + def.id
		var desc := tr(def.desc_key)
		card.tooltip_text = desc if desc != def.desc_key else ""
		card.disabled = true
		card.pressed.connect(func() -> void: settings_changed.emit({"difficulty": def.id}))
		box.add_child(card)
		difficulty_cards[def.id] = card


## What a difficulty changes, short, out of its own numbers: "урон врагов +50% · рост угрозы +70%". A dial's words are
## TIER_<ID>, a rule's TIER_RULE_<ID>; with one of them missing the definition's description speaks for it.
static func tier_line(def: DifficultyDef) -> String:
	if def.dials.is_empty() and def.rules.is_empty():
		return Describe.t("TIER_NONE")
	var parts: PackedStringArray = []
	for id: String in def.dials:
		var by := roundi((float(def.dials[id]) - 1.0) * 100.0)
		parts.append(_tier_part("TIER_" + id.to_upper(), ("+%d%%" % by) if by >= 0 else "−%d%%" % -by))
	for id: String in def.rules:
		var value := float(def.rules[id])
		# A rule between 0 and 1 is a share: written as a percentage.
		parts.append(_tier_part("TIER_RULE_" + id.to_upper(),
			"%d%%" % roundi(value * 100.0) if value > 0.0 and value < 1.0 else Describe.number(value)))
	return Describe.t(def.desc_key) if "" in parts else " · ".join(parts)


static func _tier_part(key: String, value: String) -> String:
	var text := Describe.t(key)
	return "" if text == key or "%s" not in text else text % value


## The button that opens the picker, and what is on: everybody sees it, the host switches.
func _build_modifiers(box: VBoxContainer) -> void:
	if Content.modifiers.is_empty():
		return
	_modifiers = VBoxContainer.new()
	_modifiers.name = "Modifiers"
	_modifiers.add_theme_constant_override("separation", 4)
	_modifiers.visible = false
	box.add_child(_modifiers)
	modifiers_button = _button("LOBBY_MODIFIERS_BUTTON", open_modifiers)
	modifiers_button.name = "OpenModifiers"
	# A long word on a narrow card.
	modifiers_button.add_theme_font_size_override("font_size", 18)
	_modifiers.add_child(modifiers_button)
	_modifier_names = _text("", 13, UiStyle.text_dim)
	_modifiers.add_child(_modifier_names)


func open_modifiers() -> void:
	if modifier_picker or _settings.is_empty():
		return
	modifier_picker = ModifierPicker.new()
	modifier_picker.name = "ModifierPicker"
	add_child(modifier_picker)
	modifier_picker.changed.connect(func(chosen: Array) -> void: settings_changed.emit({"modifiers": chosen}))
	modifier_picker.closed.connect(_on_picker_closed)
	modifier_picker.show_settings(_settings.get("modifiers", []), _edits)
	modifier_picker.focus_first()


func _on_picker_closed() -> void:
	modifier_picker = null
	if modifiers_button.is_visible_in_tree():
		modifiers_button.grab_focus()


## The button that opens the packs of cards, and which are left out: in every mode.
func _build_packs(box: VBoxContainer) -> void:
	if not PackPicker.shown().any(func(p: PackDef) -> bool: return p.optional()):
		return
	var column := VBoxContainer.new()
	column.name = "Packs"
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	packs_button = _button("LOBBY_PACKS_BUTTON", open_packs)
	packs_button.name = "OpenPacks"
	packs_button.add_theme_font_size_override("font_size", 18)
	column.add_child(packs_button)
	_pack_names = _text("", 13, UiStyle.text_dim)
	column.add_child(_pack_names)


func open_packs() -> void:
	if pack_picker or _settings.is_empty():
		return
	pack_picker = PackPicker.new()
	pack_picker.name = "PackPicker"
	add_child(pack_picker)
	pack_picker.changed.connect(func(off: Array) -> void: settings_changed.emit({"packs_off": off}))
	pack_picker.closed.connect(func() -> void:
		pack_picker = null
		packs_button.grab_focus())
	pack_picker.show_settings(_settings.get("packs_off", []), _edits)
	pack_picker.focus_first()


func _show_packs(host: bool) -> void:
	if packs_button == null:
		return
	var off: Array = _settings.get("packs_off", [])
	var names: PackedStringArray = []
	var total := 0
	for def: PackDef in PackPicker.shown():
		total += 1
		if def.id in off:
			names.append(Describe.label(def.name_key, def.id))
	packs_button.text = "%s · %d/%d" % [tr("LOBBY_PACKS_BUTTON").to_upper(), total - names.size(), total]
	_pack_names.text = tr("LOBBY_PACKS_ALL") if names.is_empty() else tr("LOBBY_PACKS_OFF") % ", ".join(names)
	if pack_picker:
		pack_picker.show_settings(off, host)


func _show_options(host: bool) -> void:
	_show_packs(host)
	for id: String in difficulty_cards:
		var card: ChoiceCard = difficulty_cards[id]
		card.chosen = id == _settings.get("difficulty", RunOptions.NORMAL)
		card.disabled = not host
	if _modifiers == null:
		return
	var chosen: Array = _settings.get("modifiers", [])
	var names: PackedStringArray = []
	for id: String in chosen:
		var def: ModifierDef = Content.modifiers.get(id)
		if def:
			names.append(Describe.label(def.name_key, id))
	modifiers_button.text = tr("LOBBY_MODIFIERS_BUTTON").to_upper() + (" · %d" % names.size() if not names.is_empty() else "")
	_modifier_names.text = ", ".join(names) if not names.is_empty() else tr("LOBBY_MODIFIERS_NONE")
	if modifier_picker:
		# The host went to a chapter meanwhile: nothing here to pick.
		if _modifiers.visible:
			modifier_picker.show_settings(chosen, host)
		else:
			modifier_picker.close()


func _on_unlocks_changed(_ctx: Dictionary) -> void:
	if not _settings.is_empty():
		_show_options(_edits)


func _build_bottom() -> void:
	_bottom = VBoxContainer.new()
	var box := _bottom
	box.name = "Bottom"
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(box)
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status = HudStyle.caption(22)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	character_button = _button("LOBBY_CHARACTER", open_select)
	character_button.name = "Character"
	box.add_child(character_button)
	ready_button = _button("LOBBY_READY", func() -> void:
		ready_button.disabled = true  # until the server answers
		ready_toggled.emit(not _own_ready))
	ready_button.name = "Ready"
	ready_button.custom_minimum_size.y = 58
	# A large text on a narrow canvas would push the button under the cards beside it.
	ready_button.add_theme_font_size_override("font_size", 26 if get_viewport_rect().size.x < TIGHT else 36)
	UiTheme.primary(ready_button)
	box.add_child(ready_button)


func _stepper(key: String, title: String, step: int, low: int, high: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := _text(tr(title), 16, UiStyle.text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var value := HudStyle.caption(24)
	value.custom_minimum_size = Vector2(52, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var minus := Button.new()
	var plus := Button.new()
	for pair: Array in [[minus, "−", -step], [plus, "+", step]]:
		var b: Button = pair[0]
		b.text = pair[1]
		b.disabled = true
		var by: int = pair[2]
		b.pressed.connect(func() -> void:
			if not _settings.is_empty():
				settings_changed.emit({key: clampi(int(_settings[key]) + by, low, high)}))
	row.add_child(minus)
	row.add_child(value)
	row.add_child(plus)
	steppers[key] = [minus, value, plus]
	return row


## A player: name, character, host, ready or not.
func _player_row(row: Array, own: bool) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", InkBox.make(UiStyle.raised, Vector2(12, 6), Vector2(6, 6), 31))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	panel.add_child(line)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", -4)
	line.add_child(column)
	var title := HudStyle.caption(24, UiStyle.spirit if own else UiStyle.bone)
	title.text = str(row[1]).to_upper()
	title.clip_text = true
	column.add_child(title)
	var def := Content.character(row[2])
	var facts := Describe.label(def.name_key, def.id) if def else str(row[2])
	if row[4]:
		facts += " · " + tr("LOBBY_HOST")
	var sub := HudStyle.label(14, 400, UiStyle.text_dim)
	sub.text = facts
	sub.clip_text = true
	column.add_child(sub)
	var team: TeamDef = Content.teams.get(row[5]) if row.size() > 5 else null
	if team:
		var of_team := HudStyle.label(14, 700, TeamLook.color_of(team))
		of_team.name = "Team"
		of_team.text = "%s %s" % [TeamLook.sign_of(team), tr(team.name_key)]
		of_team.clip_text = true
		column.add_child(of_team)
	var mark := HudStyle.caption(18, UiStyle.spirit if row[3] else Color(UiStyle.bone, 0.4))
	mark.text = tr("LOBBY_IS_READY" if row[3] else "LOBBY_NOT_READY").to_upper()
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(mark)
	return panel


## In a mode with teams: who deals them, or a button for each to pick one's own.
func _show_teams(list: Array, own_peer: int) -> void:
	Modal.clear(_teams)
	var mode: GameModeDef = Content.modes.get(_settings.get("mode"))
	var ids: Array = mode.teams.filter(func(id: Variant) -> bool: return Content.teams.has(id)) if mode else []
	_teams.visible = not ids.is_empty()
	if ids.is_empty():
		return
	var pick := mode.team_choice == "pick"
	_teams.add_child(_text(tr("LOBBY_TEAM_PICK" if pick else "LOBBY_TEAM_AUTO"), 14, UiStyle.text_dim))
	if not pick:
		return
	var own := ""
	for row: Array in list:
		if row[0] == own_peer and row.size() > 5:
			own = row[5]
	var buttons := HFlowContainer.new()
	_teams.add_child(buttons)
	for id: String in ids:
		var team: TeamDef = Content.teams[id]
		var button := Button.new()
		button.name = "Team_" + id
		button.text = "%s %s" % [TeamLook.sign_of(team), tr(team.name_key)]
		button.toggle_mode = true
		button.button_pressed = id == own
		button.add_theme_color_override("font_color", TeamLook.color_of(team))
		button.pressed.connect(func() -> void: team_chosen.emit(id))
		buttons.add_child(button)


## A mod of the server, and whether this game has it.
func _mod_row(mod: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := HudStyle.label(14, 400, UiStyle.text)
	label.text = "%s %s" % [mod.name, mod.version]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	var info := Mods.find(mod.id)
	var have: bool = info != null and Mods.is_loaded(mod.id) and info.version == mod.version
	var note := "LOBBY_MOD_SERVER" if mod.side == "server" else "LOBBY_MOD_HAVE" if have else "LOBBY_MOD_MISSING"
	var mark := HudStyle.label(14, 700 if note == "LOBBY_MOD_MISSING" else 400,
		UiStyle.blood if note == "LOBBY_MOD_MISSING" else UiStyle.text_dim)
	mark.name = "Mark"
	mark.text = tr(note)
	row.add_child(mark)
	return row


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.custom_minimum_size = Vector2(0, 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	return b


func _text(text: String, font_size: int, color: Color) -> Label:
	var l := HudStyle.label(font_size, 400, color)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
