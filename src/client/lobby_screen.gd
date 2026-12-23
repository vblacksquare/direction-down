class_name LobbyScreen
extends Control
## The lobby: the players on the left with the address for friends, the hero in the middle, the server's
## settings and mods on the right, the ready button at the bottom. Shows the state the server sends and reports
## what the player does; Main carries it to the Lobby node.

signal ready_toggled(ready: bool)
signal character_chosen(character: String)
signal settings_changed(values: Dictionary)
signal leave_requested
signal chat_requested

const MARGIN := 40.0
const LIST_WIDTH := 290.0
const INFO_WIDTH := 330.0
const READY_WIDTH := 300.0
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
## DifficultyDef id -> its card; empty if there is only one.
var difficulty_cards: Dictionary = {}
## Modifier id -> its CheckButton.
var modifier_buttons: Dictionary = {}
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
## The modifiers, hidden in a mode that takes none.
var _modifiers: VBoxContainer
var _own_ready := false
var _own_character := ""
var _countdown := 0.0
var _waiting := ""
## The character to go back to if the selection is left without a choice.
var _before := ""
## Modifier id -> the line that says why it is closed.
var _locked_notes: Dictionary = {}
var _edits := false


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
	friendly_fire.set_pressed_no_signal(_settings.friendly_fire)
	friendly_fire.disabled = not edits
	_show_modes(edits)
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

func _build_players() -> void:
	var slab := InkPanel.make(Vector4.ZERO, Vector2(0, 90), 23, Vector4(40, 30, 0, 30))
	slab.name = "Slab"
	slab.rough = 5.0
	_page.add_child(slab)
	slab.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	slab.offset_right = MARGIN + LIST_WIDTH + 70.0
	var column := VBoxContainer.new()
	column.name = "Players"
	column.add_theme_constant_override("separation", 8)
	_page.add_child(column)
	# A low canvas (a large interface) keeps its height for the list of players.
	var low := get_viewport_rect().size.y < 560.0
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = MARGIN
	column.offset_right = MARGIN + LIST_WIDTH
	column.offset_top = MARGIN * (0.3 if low else 1.0)
	column.offset_bottom = -MARGIN * (0.3 if low else 1.0)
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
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
	column.add_child(talk)


func _build_server() -> void:
	var panel := PanelContainer.new()
	panel.name = "Server"
	_page.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -MARGIN - INFO_WIDTH
	panel.offset_right = -MARGIN
	panel.offset_top = MARGIN
	panel.offset_bottom = -MARGIN
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	box.add_child(UiTheme.heading(tr("LOBBY_SERVER"), 30))
	box.add_child(UiTheme.rule())
	_host_note = _text("", 14, UiStyle.text_dim)
	box.add_child(_host_note)
	_build_modes(box)
	_build_difficulty(box)
	box.add_child(_stepper("max_players", "LOBBY_MAX_PLAYERS", PLAYER_STEP,
		MatchSettings.MIN_PLAYERS, MatchSettings.MAX_PLAYERS))
	var fire := HBoxContainer.new()
	var fire_label := _text(tr("LOBBY_FRIENDLY_FIRE"), 16, UiStyle.text)
	fire_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fire.add_child(fire_label)
	friendly_fire = CheckButton.new()
	friendly_fire.disabled = true
	friendly_fire.toggled.connect(func(on: bool) -> void: settings_changed.emit({"friendly_fire": on}))
	fire.add_child(friendly_fire)
	box.add_child(fire)
	box.add_child(_stepper("max_enemies", "LOBBY_MAX_ENEMIES", ENEMY_STEP, ENEMY_STEP, MatchSettings.MAX_ENEMIES))
	_build_modifiers(box)
	box.add_child(UiTheme.rule())
	box.add_child(UiTheme.heading(tr("LOBBY_MODS"), 24))
	_mods = VBoxContainer.new()
	_mods.add_theme_constant_override("separation", 4)
	box.add_child(_mods)
	for mod: Dictionary in server_mods:
		_mods.add_child(_mod_row(mod))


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


## Everybody sees what is on and what it does; the host switches.
func _build_modifiers(box: VBoxContainer) -> void:
	if Content.modifiers.is_empty():
		return
	_modifiers = VBoxContainer.new()
	_modifiers.name = "Modifiers"
	_modifiers.add_theme_constant_override("separation", 8)
	_modifiers.visible = false
	box.add_child(_modifiers)
	box = _modifiers
	box.add_child(UiTheme.rule())
	box.add_child(UiTheme.heading(tr("LOBBY_MODIFIERS"), 24))
	for def: ModifierDef in Content.modifiers.values():
		var row := HBoxContainer.new()
		var label := _text(tr(def.name_key), 16, UiStyle.text)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var check := CheckButton.new()
		check.name = "Modifier_" + def.id
		check.disabled = true
		check.toggled.connect(_toggle_modifier.bind(def.id))
		row.add_child(check)
		box.add_child(row)
		box.add_child(_text(tr(def.desc_key), 13, UiStyle.text_dim))
		modifier_buttons[def.id] = check
		var note := _text("", 13, UiStyle.gold)
		note.visible = false
		box.add_child(note)
		_locked_notes[def.id] = note
	Hooks.on("unlocks.changed", _on_unlocks_changed)


func _toggle_modifier(on: bool, id: String) -> void:
	if _settings.is_empty():
		return
	var chosen: Array = (_settings.get("modifiers", []) as Array).duplicate()
	chosen.erase(id)
	if on:
		chosen.append(id)
	settings_changed.emit({"modifiers": chosen})


func _show_options(host: bool) -> void:
	for id: String in difficulty_cards:
		var card: ChoiceCard = difficulty_cards[id]
		card.chosen = id == _settings.get("difficulty", RunOptions.NORMAL)
		card.disabled = not host
	for id: String in modifier_buttons:
		var check: CheckButton = modifier_buttons[id]
		var on: bool = id in _settings.get("modifiers", [])
		# Closed until somebody here has earned it; one already on can still be turned off.
		var givers := Unlocks.givers("modifier", id)
		var closed := not givers.is_empty() and not Unlocks.team_modifiers.has(id)
		check.set_pressed_no_signal(on)
		check.disabled = not host or (closed and not on)
		var note: Label = _locked_notes[id]
		note.visible = closed
		note.text = tr("LOBBY_LOCKED") % Describe.label(givers[0].desc_key, givers[0].id) if closed else ""


func _on_unlocks_changed(_ctx: Dictionary) -> void:
	if not _settings.is_empty():
		_show_options(_edits)


func _build_bottom() -> void:
	var box := VBoxContainer.new()
	box.name = "Bottom"
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(box)
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = -READY_WIDTH * 0.5
	box.offset_right = READY_WIDTH * 0.5
	box.offset_top = -MARGIN
	box.offset_bottom = -MARGIN
	_status = HudStyle.caption(22)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = READY_WIDTH
	box.add_child(_status)
	character_button = _button("LOBBY_CHARACTER", open_select)
	character_button.name = "Character"
	box.add_child(character_button)
	ready_button = _button("LOBBY_READY", func() -> void:
		ready_button.disabled = true  # until the server answers
		ready_toggled.emit(not _own_ready))
	ready_button.name = "Ready"
	ready_button.custom_minimum_size.y = 58
	ready_button.add_theme_font_size_override("font_size", 36)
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
	var mark := HudStyle.caption(18, UiStyle.spirit if row[3] else Color(UiStyle.bone, 0.4))
	mark.text = tr("LOBBY_IS_READY" if row[3] else "LOBBY_NOT_READY").to_upper()
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(mark)
	return panel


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
