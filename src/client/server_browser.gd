class_name ServerBrowser
extends Modal
## The "Servers" page of the main menu: favourites, servers joined lately and those of the local network, each with
## its state and ping, and a line to add an address by hand. Opening it asks them all again (ServerFinder).

signal join_requested(address: String)

var finder := ServerFinder.new()
var _lists: Dictionary = {}
var _headings: Dictionary = {}
## [{"section", "address", "title": Label, "state": Label}]
var _rows: Array[Dictionary] = []
var _address: LineEdit
var _name: LineEdit
var _note: Label
var _network: NetworkNote


func _ready() -> void:
	build("SERVERS_TITLE", 880.0)
	add_child(finder)
	finder.changed.connect(_show_states)
	for section: String in ["favourites", "recent", "lan"]:
		var heading := UiTheme.heading(tr("SERVERS_" + section.to_upper()), 24)
		heading.set_meta("section", true)
		body.add_child(heading)
		_headings[section] = heading
		var list := VBoxContainer.new()
		list.name = section.to_pascal_case()
		list.add_theme_constant_override("separation", 6)
		body.add_child(list)
		_lists[section] = list
	# The line for an address typed by hand, and what was wrong with it, stay under the list while it scrolls.
	var add := HBoxContainer.new()
	add.add_theme_constant_override("separation", 8)
	footer().add_child(add)
	_address = LineEdit.new()
	_address.name = "Address"
	_address.placeholder_text = tr("MENU_ADDRESS")
	_address.max_length = 80
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(_address)
	_name = LineEdit.new()
	_name.name = "ServerName"
	_name.placeholder_text = tr("SERVERS_NAME")
	_name.max_length = Discovery.MAX_NAME
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(_name)
	var keep := _small("SERVERS_ADD", add_typed)
	keep.name = "Add"
	add.add_child(keep)
	_note = Label.new()
	_note.add_theme_color_override("font_color", UiStyle.blood)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	footer().add_child(_note)
	_network = NetworkNote.new("SERVERS_REFUSED")
	footer().add_child(_network)
	add_button("SERVERS_REFRESH", refresh).name = "Refresh"
	add_button("SERVERS_CLOSE", queue_free).name = "Close"
	refresh()


func pad_focus() -> Control:
	for c in PadNav.focusables(self):
		if c.name == "Join":
			return c
	return _address


## Asks every server again.
func refresh() -> void:
	var addresses: Array = (ServerBook.favourites + ServerBook.recent).map(func(e: Dictionary) -> String: return e.address)
	_rebuild()
	finder.refresh(addresses)
	_network.look()


## The line typed by hand goes to the favourites.
func add_typed() -> void:
	var ok := ServerBook.add_favourite(_address.text, _name.text)
	_note.text = tr("SERVERS_BAD_ADDRESS")
	_note.visible = not ok
	if not ok:
		Sfx.play("ui_error")
		return
	_address.clear()
	_name.clear()
	refresh()


## What a server's state reads like. `info`: its answer, {} if none; `state` as ServerFinder's.
static func describe(state: String, info: Dictionary, ping: int) -> String:
	var tr_ := func(key: String) -> String: return String(TranslationServer.translate(key))
	if state != "answered":
		return tr_.call("SERVERS_ASKING" if state == "asking" else "SERVERS_UNKNOWN_HOST" if state == "unknown"
			else "SERVERS_SILENT")
	var mode: GameModeDef = Content.modes.get(info.mode)
	var parts: PackedStringArray = [tr_.call("SERVERS_PLAYERS") % [info.players, info.max],
		tr_.call(mode.name_key) if mode else str(info.mode)]
	if info.lobby:
		parts.append(tr_.call("SERVERS_IN_LOBBY"))
	else:
		parts.append(tr_.call("SERVERS_STAGE") % [info.stage, "%.1f" % float(info.difficulty)])
	var trouble := trouble_of(info)
	if trouble != "":
		parts.append(tr_.call(trouble))
	parts.append(tr_.call("SERVERS_PING") % ping)
	return " · ".join(parts)


## Why joining would not go straight in: a translation key, "" if it would.
static func trouble_of(info: Dictionary) -> String:
	var ours := Mods.network_signature()
	if info.more == 0 and (info.mods.size() != ours.size() or not ours.all(func(m: String) -> bool: return m in info.mods)):
		return "SERVERS_OTHER_MODS"
	if info.protocol != Net.protocol_id():
		return "SERVERS_OTHER_VERSION"
	if info.players >= info.max:
		return "SERVERS_FULL"
	return ""


static func title_of(given: String, info: Dictionary, address: String) -> String:
	if given != "":
		return given
	if info.get("name", "") != "":
		return info.name
	if info.get("host", "") != "":
		return String(TranslationServer.translate("SERVERS_GAME_OF")) % info.host
	return address


func _rebuild() -> void:
	_rows.clear()
	for section: String in _lists:
		Modal.clear(_lists[section])
	for entry: Dictionary in ServerBook.favourites:
		_row("favourites", entry.address, entry.name)
	for entry: Dictionary in ServerBook.recent:
		if not ServerBook.is_favourite(entry.address):
			_row("recent", entry.address, entry.name)
	# A section with nothing in it is not shown; with nothing kept at all, one line says what to do.
	var nothing: bool = _lists.favourites.get_child_count() == 0 and _lists.recent.get_child_count() == 0
	if nothing:
		_empty("favourites", "SERVERS_NONE")
	for section: String in ["favourites", "recent"]:
		var shown: bool = _lists[section].get_child_count() > 0
		_headings[section].visible = shown
		_lists[section].visible = shown


func _show_states() -> void:
	for found: Dictionary in finder.lan:
		if not _rows.any(func(r: Dictionary) -> bool: return r.section == "lan" and r.address == found.address):
			for child in _lists.lan.get_children():
				if child is Label:
					child.free()
			_row("lan", found.address, "")
	if _lists.lan.get_child_count() == 0:
		_empty("lan", "SERVERS_ASKING" if finder.asking else "SERVERS_NONE_FOUND")
	elif not finder.asking:
		for child in _lists.lan.get_children():
			if child is Label:
				(child as Label).text = tr("SERVERS_NONE_FOUND")
	for row in _rows:
		var known: Dictionary = {}
		if row.section == "lan":
			for found: Dictionary in finder.lan:
				if found.address == row.address:
					known = {"state": "answered", "ping": found.ping, "info": found}
		else:
			known = finder.saved.get(row.address, {})
		if known.is_empty():
			continue
		row.title.text = title_of(row.given, known.info, row.address)
		row.state.text = "%s · %s" % [row.address, describe(known.state, known.info, known.ping)]
		var tint := UiStyle.text_dim
		if known.state == "answered":
			tint = UiStyle.spirit if trouble_of(known.info) == "" else UiStyle.gold
		elif known.state != "asking":
			tint = UiStyle.blood
		_tint(row.stripe, tint)


func _empty(section: String, key: String) -> void:
	var label := Label.new()
	label.text = tr(key)
	label.add_theme_color_override("font_color", UiStyle.text_dim)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lists[section].add_child(label)


func _row(section: String, address: String, given: String) -> void:
	var slab := PanelContainer.new()
	var back := InkBox.make(UiStyle.raised, Vector2(10, 5), Vector2.ZERO, 35)
	back.rough = 1.5
	slab.add_theme_stylebox_override("panel", back)
	_lists[section].add_child(slab)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	slab.add_child(row)
	# What the server is like, at a glance.
	var stripe := Panel.new()
	stripe.name = "State"
	stripe.custom_minimum_size.x = 5.0
	_tint(stripe, UiStyle.text_dim)
	row.add_child(stripe)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var title := Label.new()
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.text = title_of(given, {}, address)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_override("font", HudStyle.font(600))
	words.add_child(title)
	var state := Label.new()
	state.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	state.text = address
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state.add_theme_font_size_override("font_size", 14)
	state.add_theme_color_override("font_color", UiStyle.text_dim)
	words.add_child(state)
	var join := _small("SERVERS_JOIN", func() -> void:
		join_requested.emit(address)
		queue_free())
	join.name = "Join"
	UiTheme.primary(join)
	row.add_child(join)
	if section == "favourites":
		var drop := _small("SERVERS_REMOVE", func() -> void:
			ServerBook.remove_favourite(address)
			refresh())
		drop.name = "Remove"
		row.add_child(drop)
	else:
		var keep := _small("SERVERS_KEEP", func() -> void:
			var shown := title.text
			ServerBook.add_favourite(address, "" if shown == address else shown)
			refresh())
		keep.name = "Keep"
		keep.disabled = ServerBook.is_favourite(address)
		row.add_child(keep)
	if section == "recent":
		var forget := _small("SERVERS_FORGET", func() -> void:
			ServerBook.forget_recent(address)
			refresh())
		forget.name = "Forget"
		row.add_child(forget)
	_rows.append({"section": section, "address": address, "given": given, "title": title, "state": state,
		"stripe": stripe})


func _tint(stripe: Panel, color: Color) -> void:
	var paint := InkBox.make(color, Vector2.ZERO, Vector2(2, 4), 36)
	paint.rough = 1.0
	stripe.add_theme_stylebox_override("panel", paint)


func _small(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size.y = 34.0
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(action)
	return b
