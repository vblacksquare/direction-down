class_name JournalScreen
extends Modal
## The journal: creatures, places and records: a list on the left, the chosen one itself on a lit stage (JournalStage)
## and what is known of it on the right; the cards are the item browser's page. What has not been met is a blank line
## and a dark shape. All of it is walked with the keys or a gamepad, the right stick turns what stands there.
## Mods add to it through "journal.page".

const TABS := ["creatures", "cards", "places", "records"]
const WIDTH_PAGE := 1100.0
const LIST_WIDTH := 290.0
const TEXT_WIDTH := 270.0
## Pixels a second the right stick reads the text on.
const SCROLL_SPEED := 600.0
const BLANK := "— — — — —"

## Given to the cards' page (ItemBrowser.left_out).
var left_out: Variant = null
var tab := "creatures"
var _tabs: Dictionary = {}  # id -> Button
var _list: VBoxContainer
var _details: VBoxContainer
var _stage: JournalStage


func _ready() -> void:
	_fill()
	Relang.watch(self, func() -> void:
		var shown := tab
		Modal.clear(self)
		_tabs.clear()
		_fill()
		show_tab(shown))


func _fill() -> void:
	build("JOURNAL_TITLE", WIDTH_PAGE, false)
	add_button("JOURNAL_BACK", queue_free)
	var bar := HBoxContainer.new()
	bar.name = "Tabs"
	bar.add_theme_constant_override("separation", 8)
	body.add_child(bar)
	for id: String in TABS:
		var b := Button.new()
		b.name = id
		b.text = tr("JOURNAL_" + id.to_upper()).to_upper()
		b.custom_minimum_size = Vector2(150, 40)
		b.toggle_mode = id != "cards"
		b.pressed.connect(open_cards if id == "cards" else show_tab.bind(id))
		bar.add_child(b)
		_tabs[id] = b
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 20)
	body.add_child(columns)
	var canvas := get_viewport_rect().size.x
	_list = _column(columns, minf(LIST_WIDTH, canvas * 0.26))
	_stage = JournalStage.new()
	_stage.name = "Stage"
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_stretch_ratio = 1.6
	columns.add_child(_stage)
	_details = _column(columns, 0.0)
	(_details.get_parent() as Control).custom_minimum_size.x = minf(TEXT_WIDTH, canvas * 0.25)
	show_tab("creatures")
	(_tabs.creatures as Button).grab_focus.call_deferred()


func _column(parent: Control, width: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size.x = width
	if width == 0.0:
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	return box


func open_cards() -> ItemBrowser:
	var page := ItemBrowser.new()
	page.left_out = left_out
	add_child(page)
	return page


func show_tab(id: String) -> void:
	tab = id
	for other: String in _tabs:
		(_tabs[other] as Button).set_pressed_no_signal(other == id)
	Modal.clear(_list)
	Modal.clear(_details)
	# The records are words alone.
	_stage.clear()
	_stage.visible = id != "records"
	match id:
		"creatures":
			var defs: Array = Content.enemies.values()
			_count(defs.filter(func(d: EnemyDef) -> bool: return Journal.seen(d.id)).size(), defs.size())
			for def: EnemyDef in defs:
				_entry(def.id, Describe.label(def.name_key, def.id).get_slice("|", 0) if Journal.seen(def.id) else "",
					_creature.bind(def), _stage.show_creature.bind(def, false))
		"places":
			for planet: Array in Journal.planets():
				_entry(planet[0].replace(":", "_"), tr(planet[1]) if Journal.did(planet[0]) else "",
					_place.bind(planet[0], planet[1], planet[2]), _raise.bind(planet[0], false))
			for def: PlaceDef in Journal.places():
				_entry(def.id, tr(def.name_key) if Journal.did(def.found_by) else "",
					_place.bind(def.found_by, def.name_key, def.desc_key), _raise.bind(def.found_by, false))
		"records":
			var defs := Journal.records()
			_count(defs.filter(func(d: RecordDef) -> bool: return Journal.has_record(d.id)).size(), defs.size())
			for def in defs:
				_entry(def.id, tr(def.title_key) if Journal.has_record(def.id) else "", _record.bind(def))
	_show_first()
	Hooks.emit("journal.page", {"screen": self, "tab": id, "list": _list, "details": _details})
	UiMotion.cascade(_list)


## The shoulder buttons go from tab to tab. The cards are a page of their own, opened by their button alone.
func pad_tab(step: int) -> void:
	var ids: Array = _tabs.keys().filter(func(id: String) -> bool: return id != "cards")
	var next: String = ids[posmod(ids.find(tab) + step, ids.size())]
	show_tab(next)
	(_tabs[next] as Button).grab_focus()


## The page is not half empty before the player picks a line: the first one already met is shown, or else the first
## one, dark, which says that it has not been met.
func _show_first() -> void:
	var first: Button = null
	for child in _list.get_children():
		if not child is Button:
			continue
		if (child as Button).text != BLANK:
			(child as Button).pressed.emit()
			return
		if first == null:
			first = child
	if first:
		first.pressed.emit()


## The line whose pages are on the right is lit.
func _mark(chosen: Button) -> void:
	for child in _list.get_children():
		if not child is Button:
			continue
		if child == chosen:
			var lit := InkBox.make(UiStyle.raised.lerp(UiStyle.spirit, 0.28), Vector2(14, 6), Vector2(4, 4), 5)
			lit.rough = 1.5
			(child as Button).add_theme_stylebox_override("normal", lit)
		else:
			(child as Button).remove_theme_stylebox_override("normal")


func _count(found: int, of: int) -> void:
	var label := HudStyle.label(15, 400, UiStyle.text_dim)
	label.text = tr("JOURNAL_COUNT") % [found, of]
	_list.add_child(label)


## One line of the list; an empty title is a blank line: there, but not met. `shadow` puts its dark shape on the
## stage then.
func _entry(id: String, title: String, show: Callable, shadow: Callable = Callable()) -> void:
	var b := Button.new()
	b.name = id
	b.text = title if title != "" else BLANK
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if title == "":
		b.add_theme_color_override("font_color", UiStyle.text_dim)
	var open := func() -> void:
		_mark(b)
		Modal.clear(_details)
		if title == "":
			_line(tr("JOURNAL_UNKNOWN"), 16, UiStyle.text_dim)
			if shadow.is_valid():
				shadow.call()
			else:
				_stage.clear()
		else:
			show.call()
	b.pressed.connect(open)
	b.focus_entered.connect(open)
	_list.add_child(b)


func _line(text: String, size: int = 16, color: Color = UiStyle.text) -> void:
	var label := HudStyle.label(size, 400, color)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.add_child(label)


func _head(text: String) -> void:
	var label := UiTheme.heading(text, 28)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.add_child(label)


## What a place is, on the stage: the structure that stands there, the heart of a camp, the globe of a planet.
func _raise(deed: String, known: bool) -> void:
	var kind := deed.get_slice(":", 0)
	var id := deed.substr(kind.length() + 1)
	if kind == "object" and Content.map_objects.has(id):
		_stage.show_object(Content.map_objects[id], known)
	elif kind == "camp" and Content.camps.has(id) and Content.enemies.has((Content.camps[id] as CampDef).core):
		_stage.show_creature(Content.enemies[(Content.camps[id] as CampDef).core], known)
	elif kind == "planet":
		_stage.show_planet(Content.planets.get(id), id, known)
	else:
		_stage.clear()


## The right stick: across turns what stands on the stage, up and down reads on; the triggers bring it closer.
func pad_look(stick: Vector2, zoom: float, delta: float) -> void:
	_stage.turn_by_stick(stick.x, delta)
	_stage.zoom_by(zoom * delta)
	var text := _details.get_parent() as ScrollContainer
	text.scroll_vertical += roundi(stick.y * SCROLL_SPEED * delta)


func _creature(def: EnemyDef) -> void:
	_stage.show_creature(def, true)
	_head(Describe.label(def.name_key, def.id).get_slice("|", 0))
	var lore := tr(def.name_key + "_LORE")
	if lore != def.name_key + "_LORE":
		_line(lore)
	var killed := Journal.killed(def.id)
	_line(tr("JOURNAL_KILLED") % killed if killed > 0 else tr("JOURNAL_NOT_KILLED"), 15, UiStyle.text_dim)
	var names: PackedStringArray = []
	for id in Journal.carried(def.id):
		var item: ItemDef = Content.items[id]
		names.append(Describe.label(item.name_key, id))
	if not names.is_empty():
		_line(tr("JOURNAL_CARRIES") % ", ".join(names), 15, UiStyle.text_dim)


func _place(deed: String, name_key: String, desc_key: String) -> void:
	_raise(deed, true)
	_head(tr(name_key))
	if tr(desc_key) != desc_key:
		_line(tr(desc_key))


func _record(def: RecordDef) -> void:
	_head(tr(def.title_key))
	_line(tr(def.text_key), 18, UiStyle.bone)
