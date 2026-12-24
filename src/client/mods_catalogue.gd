class_name ModsCatalogue
extends RefCounted
## The mods menu beyond the list: install by "author/repository", updates, profiles, and each mod's details (picture,
## description, what it needs, what it replaces). ModsMenu calls it as it builds the page; one per page.

const PICTURE := 96.0
## The most changes to other mods' definitions the details list one by one.
const MOST_CHANGES := 20

var menu: ModsMenu
## Mod id -> its details are open.
var open: Dictionary = {}
## Mod id -> the newer version its repository has.
var updates: Dictionary = {}
## Ids whose new pack waits for the next start.
var waiting: Dictionary = {}
var profiles_open := false
var busy := false
## What the last action said.
var message := ""
## What the search field holds: the list shows the mods that have every word of it.
var query := ""
var _repo := ""
var _profile_name := ""
var _chosen := ""
var _shared_text := ""


func _init(p_menu: ModsMenu) -> void:
	menu = p_menu


## Above the list.
func add_tools() -> void:
	var row := _row()
	var field := LineEdit.new()
	field.name = "Repo"
	field.placeholder_text = menu.tr("MODS_INSTALL_HINT")
	field.text = _repo
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_changed.connect(func(text: String) -> void: _repo = text)
	field.text_submitted.connect(func(_text: String) -> void: install())
	row.add_child(field)
	row.add_child(_button("MODS_INSTALL", install, busy, "Install"))
	menu.body.add_child(row)
	row = _row()
	row.add_child(_button("MODS_CHECK_UPDATES", check_updates, busy, "Check"))
	row.add_child(_button("MODS_PROFILES", func() -> void:
		profiles_open = not profiles_open
		menu.refresh_later(), false, "Profiles"))
	menu.body.add_child(row)
	if message != "":
		menu.add_text(message, UiStyle.gold).name = "Message"
	if profiles_open:
		_profiles()


## The search field, right above the list it narrows.
func add_search() -> void:
	var field := LineEdit.new()
	field.name = "Search"
	field.placeholder_text = menu.tr("MODS_SEARCH_HINT")
	field.clear_button_enabled = true
	field.text = query
	field.text_changed.connect(func(text: String) -> void:
		query = text
		menu.filter())
	menu.body.add_child(field)


## Whether a mod is what the search asks for: every word of it in the name, the id, the author or a tag, where a tag is
## found by its names and other words in both languages (ModTags), an ending more or less.
func matches(info: ModInfo) -> bool:
	var texts := PackedStringArray([info.name, info.id, info.author])
	var stems := PackedStringArray()
	for tag: String in info.tags:
		stems.append_array(ModTags.words_of(tag))
	var all := _plain(" \n ".join(texts + stems))
	for word in _plain(query).split(" ", false):
		if word not in all and not Array(stems).any(func(stem: String) -> bool:
				return stem.length() >= 4 and word.length() <= stem.length() + 4 and word.begins_with(_plain(stem))):
			return false
	return true


## A mod's tags by name, in the language of the game.
func tag_names(info: ModInfo) -> String:
	var language := TranslationServer.get_locale()
	return " · ".join(info.tags.map(func(tag: String) -> String: return ModTags.name_of(tag, language)))


## Lower case, with ё typed either way.
static func _plain(text: String) -> String:
	return text.to_lower().replace(char(0x451), char(0x435))


## Under a mod's row, if it is open.
func add_details(info: ModInfo) -> void:
	if not open.get(info.id, false):
		return
	var box := HBoxContainer.new()
	box.name = "Details_" + info.id
	box.add_theme_constant_override("separation", 14)
	var picture := ModLibrary.picture(info)
	if picture:
		var shown := TextureRect.new()
		shown.name = "Picture"
		shown.texture = picture
		shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shown.custom_minimum_size = Vector2(PICTURE, PICTURE)
		shown.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		box.add_child(shown)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for line: Array in details(info):
		var label := Label.new()
		label.text = line[0]
		label.modulate = line[1]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(label)
	if updates.has(info.id):
		var update := _button("MODS_UPDATE", update_mod.bind(info.id), busy, "Update")
		update.text = (menu.tr("MODS_UPDATE") % updates[info.id]).to_upper()
		update.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(update)
	box.add_child(column)
	menu.body.add_child(box)
	Hooks.emit("mods.details", {"screen": menu, "info": info, "box": column})


## What the details say: [text, color].
func details(info: ModInfo) -> Array:
	var out: Array = []
	var about := ModLibrary.description(info)
	out.append([about if about != "" else menu.tr("MODS_NO_DESCRIPTION"), Color.WHITE if about != "" else UiStyle.text_dim])
	out.append([menu.tr("MODS_VERSION") % [info.version, info.id], UiStyle.text_dim])
	for need in ModLibrary.dependencies(info):
		out.append([menu.tr(need.get("key", "MODS_NEED_" + need.state.to_upper())) % [need.id, need.least, need.have],
			UiStyle.text_dim if need.state == "ok" else UiStyle.gold])
	var files := ModLibrary.replaced_files(info)
	if not files.is_empty():
		out.append([menu.tr("MODS_REPLACES_FILES") % ", ".join(files.slice(0, 8).map(_short)), UiStyle.gold])
	for taken in ModLibrary.replaced_definitions(info.id):
		out.append([menu.tr("MODS_REPLACES") % [_kind(taken.kind), taken.name, _mod_name(taken.from)], UiStyle.gold])
	# A patch of "*" may change hundreds: the first ones are named, the rest are counted.
	var changed := ModLibrary.changed_definitions(info.id)
	for change: Dictionary in changed.slice(0, MOST_CHANGES):
		var text := "MODS_REMOVES" if change.fields == "" else "MODS_PATCHES"
		var values: Array = [_kind(change.kind), change.name, _mod_name(change.from)]
		if change.fields != "":
			values.append(change.fields)
		out.append([menu.tr(text) % values, UiStyle.gold])
	if changed.size() > MOST_CHANGES:
		out.append([menu.tr("MODS_CHANGES_MORE") % (changed.size() - MOST_CHANGES), UiStyle.gold])
	var source := ModLibrary.source_of(info)
	if source != "":
		out.append(["github.com/" + source.get_slice("@", 0), UiStyle.text_dim])
	if info.source != "":
		out.append([menu.tr("MODS_FROM_FOLDER") % info.source, UiStyle.text_dim])
	return out


## The line about two mods that replace one file of the game, by what the file is.
func conflict(path: String, ids: Array) -> String:
	return menu.tr("MODS_CONFLICT_AT") % [", ".join(ids.map(_mod_name)), _short(path), _mod_name(ids[-1])]


func _short(path: String) -> String:
	var kind := "FILE"
	match path.get_extension().to_lower():
		"gd", "gdc": kind = "SCRIPT"
		"tscn", "tres", "scn": kind = "SCENE"
		"png", "jpg", "jpeg", "webp", "svg": kind = "PICTURE"
		"glb", "gltf": kind = "MODEL"
		"wav", "ogg", "mp3": kind = "SOUND"
		"json": kind = "DATA"
	return "%s %s" % [menu.tr("MODS_FILE_" + kind), path.trim_prefix("res://")]


func _kind(kind: String) -> String:
	var key := "MODS_KIND_" + kind.to_upper().replace(" ", "_")
	var text := menu.tr(key)
	return kind if text == key else text


func _mod_name(id: String) -> String:
	var info := Mods.find(id)
	return info.name if info else id


# --- Actions ------------------------------------------------------------------

func install() -> void:
	var repo := ModDownloader.repo_of(_repo)
	if repo == "":
		_say(menu.tr("MODS_ERROR_REPO"))
		return
	var result := await _download(func(downloader: ModDownloader) -> Dictionary: return await downloader.install(repo))
	if result.is_empty():
		return
	for info: ModInfo in result.installed:
		open[info.id] = true
		if Mods.is_loaded(info.id):
			waiting[info.id] = info.version
	if not result.installed.is_empty():
		Mods.save_config()
		_repo = ""
	_say("\n".join(result.errors + result.installed.map(func(m: ModInfo) -> String:
		return menu.tr("MODS_INSTALLED") % [m.name, m.version])))


func check_updates() -> void:
	var sourced := Mods.discovered.filter(func(m: ModInfo) -> bool:
		return not m.builtin and m.source == "" and ModLibrary.source_of(m) != "")
	if sourced.is_empty():
		_say(menu.tr("MODS_NO_SOURCES"))
		return
	var errors: Array = []
	var found := await _download(func(downloader: ModDownloader) -> Dictionary:
		var newer: Dictionary = {}
		for info: ModInfo in sourced:
			downloader.progress.emit(menu.tr("MODS_CHECKING") % info.name)
			var answer := await downloader.newer(info)
			if answer.error != "":
				errors.append(answer.error)
			elif answer.version != "" and not waiting.has(info.id):
				newer[info.id] = answer.version
		return newer)
	if not menu.is_inside_tree():
		return
	updates = found
	for id: String in updates:
		open[id] = true
	_say("\n".join(errors + [menu.tr("MODS_UPDATES_FOUND") % updates.size() if not updates.is_empty()
		else menu.tr("MODS_UP_TO_DATE")]))


func update_mod(id: String) -> void:
	var info := Mods.find(id)
	var source := ModLibrary.source_of(info).get_slice("@", 0)
	var result := await _download(func(downloader: ModDownloader) -> Dictionary: return await downloader.install(source))
	if result.is_empty():
		return
	for done: ModInfo in result.installed:
		updates.erase(done.id)
		waiting[done.id] = done.version
	_say("\n".join(result.errors + result.installed.map(func(m: ModInfo) -> String:
		return menu.tr("MODS_UPDATED") % [m.name, m.version])))


## Runs `work` with a downloader, one at a time; {} if another is at it or the page was left meanwhile.
func _download(work: Callable) -> Dictionary:
	if busy:
		return {}
	busy = true
	var downloader := ModDownloader.new()
	menu.add_child(downloader)
	downloader.progress.connect(_say)
	menu.refresh_later()
	var out: Dictionary = await work.call(downloader)
	if not is_instance_valid(menu) or not is_instance_valid(downloader):
		return {}
	downloader.queue_free()
	busy = false
	return out


func _say(text: String) -> void:
	message = text
	menu.refresh_later()


# --- Profiles -----------------------------------------------------------------

func _profiles() -> void:
	var names := ModLibrary.profiles().keys()
	if _chosen not in names:
		_chosen = "" if names.is_empty() else str(names[0])
	var row := _row()
	var list := OptionButton.new()
	list.name = "ProfileList"
	list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for name: String in names:
		list.add_item(name)
	list.disabled = names.is_empty()
	if not names.is_empty():
		list.select(names.find(_chosen))
	list.item_selected.connect(func(i: int) -> void: _chosen = str(names[i]))
	row.add_child(list)
	row.add_child(_button("MODS_PROFILE_APPLY", apply_profile, names.is_empty(), "Apply"))
	row.add_child(_button("MODS_PROFILE_EXPORT", export_profile, names.is_empty(), "Export"))
	row.add_child(_button("MODS_PROFILE_DELETE", delete_profile, names.is_empty(), "Delete"))
	menu.body.add_child(row)
	row = _row()
	var field := LineEdit.new()
	field.name = "ProfileName"
	field.placeholder_text = menu.tr("MODS_PROFILE_NAME")
	field.text = _profile_name
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_changed.connect(func(text: String) -> void: _profile_name = text)
	row.add_child(field)
	row.add_child(_button("MODS_PROFILE_SAVE", save_profile, false, "Save"))
	menu.body.add_child(row)
	var text := TextEdit.new()
	text.name = "ProfileText"
	text.placeholder_text = menu.tr("MODS_PROFILE_TEXT")
	text.text = _shared_text
	text.custom_minimum_size = Vector2(0, 110)
	text.text_changed.connect(func() -> void: _shared_text = text.text)
	menu.body.add_child(text)
	row = _row()
	row.add_child(_button("MODS_PROFILE_IMPORT", import_profile, false, "Import"))
	menu.body.add_child(row)


func save_profile() -> void:
	var name := ModLibrary.clean_name(_profile_name)
	if name == "":
		_say(menu.tr("MODS_PROFILE_NO_NAME"))
		return
	ModLibrary.save_profile(name)
	_chosen = name
	_profile_name = ""
	_say(menu.tr("MODS_PROFILE_SAVED") % name)


func apply_profile() -> void:
	var missing := ModLibrary.apply_profile(_chosen)
	_say(menu.tr("MODS_PROFILE_APPLIED") % _chosen if missing.is_empty()
		else menu.tr("MODS_PROFILE_MISSING") % [_chosen, ", ".join(missing)])


func delete_profile() -> void:
	ModLibrary.delete_profile(_chosen)
	_say("")


func export_profile() -> void:
	_shared_text = ModLibrary.export_profile(_chosen)
	DisplayServer.clipboard_set(_shared_text)
	_say(menu.tr("MODS_PROFILE_COPIED"))


func import_profile() -> void:
	var result := ModLibrary.import_profile(_shared_text)
	if result.is_empty():
		_say(menu.tr("MODS_PROFILE_BAD"))
		return
	_chosen = result.name
	var lines: Array = [menu.tr("MODS_PROFILE_IMPORTED") % result.name]
	for mod: Array in result.missing:
		lines.append(menu.tr("MODS_PROFILE_LACKS") % [mod[0], mod[1] if mod[1] != "" else "—"])
	_say("\n".join(lines))


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	return row


func _button(key: String, action: Callable, disabled: bool, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = menu.tr(key).to_upper()
	b.disabled = disabled
	b.pressed.connect(action)
	return b
