class_name PackPicker
extends Modal
## A player's own packs of cards, over the lobby: each with its picture, what it is about and how many cards it has.
## What this player opens gives no card of a pack they have switched off; one that is always there (PackDef.always)
## cannot be switched off, and one the server leaves out cannot be switched on. It shows what show_settings() is told
## and asks for a change with `changed`.

signal changed(packs_off: Array)
signal closed

const PICTURE := 64.0
const DIMMED := 0.45

## PackDef id -> its CheckButton.
var checks: Dictionary = {}
## PackDef id -> what is dimmed when it is off.
var _looks: Dictionary = {}
## PackDef id -> the note that the server leaves it out.
var _server_notes: Dictionary = {}
var _cards: GridContainer
var _count: Label
## Said where a saved run keeps the packs this player had in it.
var _held: Label
var _off: Array = []
var _close: Button


## The packs shown to the player: those chests give cards of, in the order they were registered.
static func shown() -> Array:
	return Content.packs.values().filter(func(p: PackDef) -> bool:
		return p.weight > 0.0 and not cards_of(p.id).is_empty())


static func cards_of(pack: String) -> Array:
	return Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack == pack and d.chest_allowed)


func _ready() -> void:
	build("LOBBY_PACKS", 940.0)
	_held = add_text(tr("LOBBY_PACKS_HELD"), UiStyle.text_dim)
	_held.visible = false
	add_text(tr("LOBBY_PACKS_ABOUT"), UiStyle.text_dim)
	_count = HudStyle.caption(22, UiStyle.spirit)
	body.add_child(_count)
	_cards = ToggleCard.grid()
	body.add_child(_cards)
	for def: PackDef in shown():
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


## `off`: the packs this player leaves out; `server_off`: those the server leaves out for everybody; `held`: whether the
## player's choice is fixed, as in a saved run.
func show_settings(off: Array, server_off: Array, held: bool = false) -> void:
	_off = off
	_held.visible = held
	var on_count := 0
	for id: String in checks:
		var here := id not in server_off
		var on := here and id not in off
		var check: CheckButton = checks[id]
		check.set_pressed_no_signal(on)
		check.disabled = held or not here or not (Content.packs[id] as PackDef).optional()
		(_server_notes[id] as Label).visible = not here
		(check.get_parent().get_parent() as ToggleCard).restyle()
		(_looks[id] as Control).modulate.a = 1.0 if on else DIMMED
		if on:
			on_count += 1
	_count.text = (tr("LOBBY_PACKS_ON") % [on_count, checks.size()]).to_upper()


func close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _row(def: PackDef) -> Control:
	var look := HBoxContainer.new()
	look.add_theme_constant_override("separation", 12)
	_looks[def.id] = look
	look.add_child(_picture(def))
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 0)
	look.add_child(column)
	var title := HudStyle.caption(22, def.color)
	title.text = Describe.label(def.name_key, def.id).to_upper()
	column.add_child(title)
	var desc := tr(def.desc_key)
	if desc != def.desc_key:
		column.add_child(_line(desc, UiStyle.text))
	var facts := Describe.t("ITEMS_COUNT").format([cards_of(def.id).size()])
	column.add_child(_line(facts if def.optional() else facts + " · " + tr("LOBBY_PACK_ALWAYS"), UiStyle.text_dim))
	var server_note := _line(tr("LOBBY_PACK_SERVER_OFF"), UiStyle.gold)
	server_note.visible = false
	_server_notes[def.id] = server_note
	column.add_child(server_note)
	var check := CheckButton.new()
	check.name = "Pack_" + def.id
	check.toggled.connect(_toggle.bind(def.id))
	checks[def.id] = check
	return ToggleCard.make(look, check)


func _picture(def: PackDef) -> Control:
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(PICTURE, PICTURE)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.texture = HudStyle.icon(def.mod_id, "pack_" + def.id)
	if picture.texture and not HudStyle.is_picture(picture.texture):
		picture.modulate = def.color
	return picture


func _toggle(on: bool, id: String) -> void:
	var now: Array = _off.duplicate()
	now.erase(id)
	if not on:
		now.append(id)
	_off = now
	changed.emit(now)


func _line(text: String, color: Color) -> Label:
	var label := HudStyle.label(14, 400, color)
	label.add_theme_constant_override("shadow_outline_size", 0)  # small words on a card, not over the world
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
