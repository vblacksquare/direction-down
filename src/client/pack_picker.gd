class_name PackPicker
extends Modal
## A player's own packs of cards, over the lobby: each with its picture, how it plays, how many cards of each rarity it
## has and its rarest ones by name (what they do: in their tips), and a way to all of its cards (ItemBrowser).
## What this player opens gives no card of a pack they have switched off; one that is always there (PackDef.always)
## cannot be switched off, and one the server leaves out cannot be switched on. It shows what show_settings() is told
## and asks for a change with `changed`.

signal changed(packs_off: Array)
signal closed

const PICTURE := 64.0
const DIMMED := 0.45
const WIDTH_OF_PAGE := 1120.0
## Side of the picture beside the name of a card.
const CARD_ICON := 26.0

## PackDef id -> its CheckButton.
var checks: Dictionary = {}
## PackDef id -> the button to its cards.
var browse: Dictionary = {}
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


## Rarity id -> the pack's cards of it, the commonest rarity first.
static func by_rarity(pack: String) -> Dictionary:
	var out := {}
	var cards := cards_of(pack)
	var ids := Content.rarities.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return (Content.rarities[a] as RarityDef).weight > (Content.rarities[b] as RarityDef).weight)
	for id: String in ids:
		var those := cards.filter(func(d: ItemDef) -> bool: return d.rarity == id)
		if not those.is_empty():
			out[id] = those
	return out


func _ready() -> void:
	build("LOBBY_PACKS", WIDTH_OF_PAGE)
	_held = add_text(tr("LOBBY_PACKS_HELD"), UiStyle.text_dim)
	_held.visible = false
	add_text(tr("LOBBY_PACKS_ABOUT"), UiStyle.text_dim)
	_count = HudStyle.caption(22, UiStyle.spirit)
	body.add_child(_count)
	_cards = ToggleCard.grid()
	body.add_child(_cards)
	for def: PackDef in shown():
		_cards.add_child(_row(def))
	_close = add_button("MODIFIERS_CLOSE", close)
	_close.set_meta(Sfx.CLICK_META, "ui_back")
	resized.connect(_arrange)
	_arrange()


func _arrange() -> void:
	ToggleCard.arrange(_cards, size.x)
	_link()


## The way of a gamepad and the arrow keys: down a column from a pack's switch to its cards to the next pack, and
## across the rows. Left to itself the engine jumps over packs, as the two stand at different ends of a card.
func _link() -> void:
	var ids := checks.keys()
	var columns := _cards.columns
	for i in ids.size():
		var check: Control = checks[ids[i]]
		var all: Control = browse[ids[i]]
		_join(check, SIDE_BOTTOM, all, SIDE_TOP)
		check.focus_neighbor_left = check.get_path_to(all)
		all.focus_neighbor_right = all.get_path_to(check)
		if i + columns < ids.size():
			_join(all, SIDE_BOTTOM, checks[ids[i + columns]], SIDE_TOP)
		else:
			all.focus_neighbor_bottom = all.get_path_to(_close)
		var next: Control = browse[ids[i + 1]] if columns > 1 and i % columns == 0 and i + 1 < ids.size() else null
		if next:
			_join(check, SIDE_RIGHT, next, SIDE_LEFT)
	_close.focus_neighbor_top = _close.get_path_to(browse[ids[-1]])


func _join(from: Control, side: Side, to: Control, back: Side) -> void:
	from.set_focus_neighbor(side, from.get_path_to(to))
	to.set_focus_neighbor(back, to.get_path_to(from))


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


## All the cards of a pack, over this page.
func open_cards(id: String) -> ItemBrowser:
	var page := ItemBrowser.new()
	page.left_out = _off
	add_child(page)
	page.show_pack(id)
	# On the pack asked for, not on the first of the list.
	(page.pad_focus() as Control).grab_focus.call_deferred()
	return page


func _row(def: PackDef) -> Control:
	var whole := VBoxContainer.new()
	whole.add_theme_constant_override("separation", 6)
	_looks[def.id] = whole
	var look := HBoxContainer.new()
	look.add_theme_constant_override("separation", 12)
	whole.add_child(look)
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
	var cards := by_rarity(def.id)
	whole.add_child(_counts(cards))
	whole.add_child(_rarest(cards))
	var all := Button.new()
	all.name = "Cards_" + def.id
	all.text = tr("LOBBY_PACK_CARDS")
	all.add_theme_font_size_override("font_size", 14)
	all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.set_meta(Sfx.CLICK_META, "ui_open")
	all.pressed.connect(open_cards.bind(def.id))
	browse[def.id] = all
	whole.add_child(all)
	var server_note := _line(tr("LOBBY_PACK_SERVER_OFF"), UiStyle.gold)
	server_note.visible = false
	_server_notes[def.id] = server_note
	column.add_child(server_note)
	var check := CheckButton.new()
	check.name = "Pack_" + def.id
	check.toggled.connect(_toggle.bind(def.id))
	checks[def.id] = check
	return ToggleCard.make(whole, check)


## "Обычная · 9   Необычная · 7   Легендарная · 7", each in its colour.
func _counts(cards: Dictionary) -> Control:
	var row := HFlowContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("h_separation", 16)
	row.add_theme_constant_override("v_separation", 0)
	for id: String in cards:
		var label := HudStyle.label(14, 600, Content.rarity_color(id))
		label.text = "%s · %d" % [Content.rarity_name(id), (cards[id] as Array).size()]
		row.add_child(label)
	return row


## The cards of the pack's rarest rarity: their pictures and names, and what each does under the mouse.
func _rarest(cards: Dictionary) -> Control:
	var row := HFlowContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("h_separation", 14)
	row.add_theme_constant_override("v_separation", 4)
	for def: ItemDef in cards.values()[-1] if not cards.is_empty() else []:
		var card := HBoxContainer.new()
		# The card under it still takes the press.
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.tooltip_text = "%s\n%s\n%s" % [Describe.label(def.name_key, def.id), Describe.short(def, 1),
			Describe.power_line(def, 1)]
		card.add_theme_constant_override("separation", 5)
		card.add_child(HudWidgets.ItemIcon.new(def, 1, CARD_ICON))
		var label := HudStyle.label(14, 400, UiStyle.text)
		label.text = Describe.label(def.name_key, def.id)
		card.add_child(label)
		row.add_child(card)
	return row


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
