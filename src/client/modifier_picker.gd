class_name ModifierPicker
extends Modal
## The run modifiers of a trial, over the lobby: each with its name and what it does, a closed one with what opens it,
## and how many are on. Everybody sees the host's choice; only the host switches. It shows what show_settings() is told
## and asks for a change with `changed`.

signal changed(modifiers: Array)
signal closed

## ModifierDef id -> its CheckButton.
var checks: Dictionary = {}
## ModifierDef id -> the line that says why it is closed.
var _notes: Dictionary = {}
var _count: Label
var _guest: Label
var _cards: GridContainer
var _chosen: Array = []
var _close: Button


func _ready() -> void:
	build("LOBBY_MODIFIERS", 940.0)
	_guest = add_text(tr("LOBBY_HOST_ONLY"), UiStyle.text_dim)
	_count = HudStyle.caption(22, UiStyle.spirit)
	body.add_child(_count)
	_cards = ToggleCard.grid()
	body.add_child(_cards)
	for def: ModifierDef in Content.modifiers.values():
		_cards.add_child(_row(def))
	resized.connect(func() -> void: ToggleCard.arrange(_cards, size.x))
	_close = add_button("MODIFIERS_CLOSE", close)
	_close.set_meta(Sfx.CLICK_META, "ui_back")


func pad_focus() -> Control:
	for check: CheckButton in checks.values():
		if not check.disabled:
			return check
	return _close


## Where keyboard focus starts, too.
func focus_first() -> void:
	pad_focus().grab_focus()


## `chosen`: the modifiers that are on; `host`: whether this player may switch them.
func show_settings(chosen: Array, host: bool) -> void:
	_chosen = chosen
	_guest.visible = not host
	var on_count := 0
	for id: String in checks:
		var check: CheckButton = checks[id]
		var on := id in chosen
		# Closed until somebody here has earned it; one already on can still be turned off.
		var givers := Unlocks.givers("modifier", id)
		var locked := not givers.is_empty() and not Unlocks.team_modifiers.has(id)
		check.set_pressed_no_signal(on)
		check.disabled = not host or (locked and not on)
		(check.get_parent().get_parent() as ToggleCard).restyle()
		var note: Label = _notes[id]
		note.visible = locked
		note.text = tr("LOBBY_LOCKED") % Describe.label(givers[0].desc_key, givers[0].id) if locked else ""
		if on:
			on_count += 1
	_count.text = (tr("LOBBY_MODIFIERS_ON") % [on_count, checks.size()]).to_upper()


func close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _row(def: ModifierDef) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	var title := HudStyle.caption(22)
	title.text = Describe.label(def.name_key, def.id).to_upper()
	column.add_child(title)
	var desc := tr(def.desc_key)
	column.add_child(_line(desc if desc != def.desc_key else "", UiStyle.text))
	var note := _line("", UiStyle.gold)
	note.visible = false
	column.add_child(note)
	_notes[def.id] = note
	var check := CheckButton.new()
	check.name = "Modifier_" + def.id
	check.toggled.connect(_toggle.bind(def.id))
	checks[def.id] = check
	return ToggleCard.make(column, check)


func _toggle(on: bool, id: String) -> void:
	var now: Array = _chosen.duplicate()
	now.erase(id)
	if on:
		now.append(id)
	_chosen = now
	changed.emit(now)


func _line(text: String, color: Color) -> Label:
	var label := HudStyle.label(14, 400, color)
	label.add_theme_constant_override("shadow_outline_size", 0)  # small words on a card, not over the world
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
