class_name ServerBrowser
extends Modal
## The "Servers" page of the main menu: favourites, servers joined lately and those of the local network, each with
## its state and ping, and a line to add an address by hand. Opening it asks them all again (ServerFinder).

signal join_requested(address: String)

var finder := ServerFinder.new()
var _lists: Dictionary = {}
## [{"section", "address", "title": Label, "state": Label}]
var _rows: Array[Dictionary] = []
var _address: LineEdit
var _name: LineEdit
var _note: Label


func _ready() -> void:
	build("SERVERS_TITLE")
	add_child(finder)
	finder.changed.connect(_show_states)
	for section: String in ["favourites", "recent", "lan"]:
		var heading := UiTheme.heading(tr("SERVERS_" + section.to_upper()), 24)
		heading.set_meta("section", true)
		body.add_child(heading)
		var list := VBoxContainer.new()
		list.name = section.to_pascal_case()
		list.add_theme_constant_override("separation", 6)
		body.add_child(list)
		_lists[section] = list
	body.add_child(UiTheme.rule())
	var add := HBoxContainer.new()
	add.add_theme_constant_override("separation", 8)
	body.add_child(add)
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
	_note = add_text("", UiStyle.blood)
	_note.visible = false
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
	for section: String in ["favourites", "recent"]:
		if _lists[section].get_child_count() == 0:
			_empty(section, "SERVERS_NONE")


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


func _empty(section: String, key: String) -> void:
	var label := Label.new()
	label.text = tr(key)
	label.add_theme_color_override("font_color", UiStyle.text_dim)
	_lists[section].add_child(label)


func _row(section: String, address: String, given: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_lists[section].add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var title := Label.new()
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.text = title_of(given, {}, address)
	title.clip_text = true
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
	_rows.append({"section": section, "address": address, "given": given, "title": title, "state": state})


func _small(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action)
	return b
