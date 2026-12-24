class_name TradePanel
extends Control
## Client: the choices of a map object that sells or takes something (MapObjectDef.choices), as a panel over the game:
## a card per choice, all of them focusable buttons, so mouse, keyboard and a pad work alike: it is a screen of the
## gamepad's (PadNav), so the d-pad goes over the cards and the hero stays still. It shows what the object and the
## player's items say now, and closes on Esc, the interact key, walking away or the object being spent.
## The server decides every choice (MapObjects.choose).

const CARD := Vector2(230, 250)
const ICON := 56.0
const GAP := 12
const MARGIN := 24
const WATCH_EVERY := 0.2
## Metres past the reach of the interact key at which the panel gives up.
const LEASH := 1.0

var world: World
var object_id := 0
## The rows on screen, as MapObjectDef.choices gave them.
var rows: Array = []
var cards: HFlowContainer
var close_button: Button

var _gold: Label
var _empty: Label
var _wait := 0.0
var _shown := ""
## Closed by the interact key and waiting for it to be let go: the player would read the same press once the mouse is
## caught again, and open the panel anew.
var _closing := false


## Opens the panel of an object on the local player's screen, in place of any other. Null if there is nothing to show
## it on.
static func open(p_world: World, id: int) -> TradePanel:
	if p_world.hud == null or p_world.local_player == null or not p_world.objects.list.has(id):
		return null
	var old := p_world.hud.get_node_or_null("TradePanel")
	if old:
		old.name = "TradePanelClosing"
		old.queue_free()
	var panel := TradePanel.new()
	panel.name = "TradePanel"
	panel.world = p_world
	panel.object_id = id
	p_world.hud.add_child(panel)
	if not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return panel


func _init() -> void:
	add_to_group(PadNav.GROUP)


func pad_focus() -> Control:
	return cards.get_child(0) as Control if cards.get_child_count() > 0 else close_button


## Gamepad B.
func pad_back() -> void:
	close()


func _ready() -> void:
	# The cards are written once: on a change of language the panel closes, and opens again in the new one.
	Relang.watch(self, close)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var def := MapObjects.def_of(_object())
	var shade := UiTheme.backdrop(0.6)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var title := UiTheme.heading(Describe.label(def.name_key, def.id), 38)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var about := "OBJECT_%s_DESC" % def.id.to_upper()
	if Describe.t(about) != about:
		var line := HudStyle.caption(18, UiStyle.dim)
		line.text = Describe.t(about)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(line)
	_gold = HudStyle.caption(22)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_gold)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	cards = HFlowContainer.new()
	cards.alignment = FlowContainer.ALIGNMENT_CENTER
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("h_separation", GAP)
	cards.add_theme_constant_override("v_separation", GAP)
	scroll.add_child(cards)
	_empty = HudStyle.caption(22, UiStyle.dim)
	_empty.text = Describe.t("TRADE_NOTHING")
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_empty)

	close_button = Button.new()
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(close)
	column.add_child(close_button)
	refresh()
	_focus(0)


func _process(delta: float) -> void:
	if _closing:
		if not Input.is_action_pressed("interact"):
			_leave()
		return
	if _over():
		close()
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = WATCH_EVERY
		refresh()


## Ahead of the game's own reading of these keys: Esc closes the panel and does not open the menu.
func _input(event: InputEvent) -> void:
	# A pad's button may be both the accept and the interact key: then it presses the focused button.
	if _closing or event.is_echo() or event.is_action_pressed("ui_accept"):
		return
	if event.is_action_pressed("toggle_mouse") or event.is_action_pressed("ui_cancel") \
			or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		# Closing is all this press does: the hero gets no crouch or use out of it.
		if Binds.is_pad(event):
			Gamepad.take(event)
		close()


func close() -> void:
	if _closing or is_queued_for_deletion():
		return
	name = "TradePanelClosing"
	if Input.is_action_pressed("interact"):
		_closing = true
		visible = false
	else:
		_leave()


func _leave() -> void:
	queue_free()
	# Not under the game's menu or the end screen, nor when another panel has taken this one's place.
	if world.hud and not world.hud.menu_open and not world.hud.console_open and not world.run_over \
			and world.hud.get_node_or_null("TradePanel") == null and not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Sends the choice to the server, which may refuse it (the player is told why).
func choose(index: int) -> void:
	if index >= 0 and index < rows.size() and bool(rows[index].get("enabled", true)):
		world.request_choice(object_id, rows[index].key)


func _object() -> Dictionary:
	return world.objects.list.get(object_id, {})


func _over() -> bool:
	var o := _object()
	var p := world.local_player
	return o.is_empty() or o.used or p == null or not p.alive or world.run_over or (world.hud != null and world.hud.menu_open) \
		or p.position.distance_to(o.pos) > MapObjects.use_range(o) + LEASH


## Builds the cards anew when something on them has changed; the focus stays where it was.
func refresh() -> void:
	var o := _object()
	var p := world.local_player
	if o.is_empty() or p == null:
		return
	var def := MapObjects.def_of(o)
	var now: Array = def.choices.call(world, p, o) if def.choices.is_valid() else []
	_gold.text = Describe.t("TRADE_GOLD") % int(p.gold)
	# The key or the button, whichever the player holds now.
	close_button.text = "%s  [%s]" % [Describe.t("TRADE_CLOSE"), Binds.hint("interact")]
	var seen := str(now)
	if seen == _shown:
		return
	_shown = seen
	rows = now
	var focused := -1
	var owner_of := get_viewport().gui_get_focus_owner()
	for i in cards.get_child_count():
		if cards.get_child(i) == owner_of:
			focused = i
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	for i in rows.size():
		cards.add_child(_card(i, rows[i]))
	_empty.visible = rows.is_empty()
	if focused >= 0:
		_focus(focused)


func _focus(index: int) -> void:
	if not is_inside_tree():
		return
	if cards.get_child_count() > 0:
		(cards.get_child(mini(index, cards.get_child_count() - 1)) as Control).grab_focus()
	else:
		close_button.grab_focus()


func _card(index: int, row: Dictionary) -> Button:
	var def: ItemDef = Content.items.get(row.item)
	var button := Button.new()
	UiTheme.card(button)
	button.custom_minimum_size = CARD
	button.pressed.connect(choose.bind(index))
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	button.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	var icon := HudWidgets.ItemIcon.new(def, 1, ICON)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	var name_line := _line(box, Describe.label(def.name_key, def.id) if def else str(row.item), 20,
		Content.rarity_color(def.rarity) if def else UiStyle.bone)
	name_line.name = "Name"
	if def:
		var owned := int(world.local_player.items.get(def.id, 0))
		var text := _line(box, Describe.short(def, owned + 1), 15, UiStyle.text)
		text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		text.clip_text = false
		button.tooltip_text = Describe.item(def, owned + 1)
	var price := int(row.get("cost", 0))
	var note := str(row.get("note", ""))
	if note != "":
		_line(box, note, 16, UiStyle.dim).name = "Note"
	if price > 0:
		var short_of: bool = price > world.local_player.gold
		_line(box, Describe.t("TRADE_PRICE") % price, 20, Color(1.0, 0.45, 0.4) if short_of else UiStyle.bone).name = "Price"
	if not bool(row.get("enabled", true)):
		box.modulate.a = 0.55
	return button


func _line(box: VBoxContainer, text: String, size: int, color: Color) -> Label:
	var l := HudStyle.caption(size, color)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(CARD.x - 24, 0)
	box.add_child(l)
	return l
