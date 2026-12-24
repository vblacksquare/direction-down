class_name ModsMenu
extends Modal
## Installed mods: enable/disable and load order. Saved at once, applied on the next start. Install, updates, profiles
## and each mod's details are ModsCatalogue's.

var catalogue := ModsCatalogue.new(self)
var _refresh_pending := false
## [ModInfo, the controls of the list that are about it]: what the search field shows and hides.
var _listed: Array = []
var _none_found: Label


func _ready() -> void:
	build("MODS_TITLE", 880.0)
	add_button("MODS_OPEN_FOLDER", _open_folder)
	add_button("MODS_BACK", queue_free)
	_refresh()
	UiMotion.cascade(body)


func _refresh() -> void:
	Modal.clear(body)
	add_text(tr("MODS_HINT"))
	add_text(tr("MODS_TRUST"), UiStyle.gold)
	if Net.has_arg(ModStart.SKIP_ARG):
		add_text(tr("MODS_SKIPPED"), UiStyle.gold)
	catalogue.add_tools()
	if Mods.discovered.any(func(info: ModInfo) -> bool: return info.id != Mods.CORE_ID):
		catalogue.add_search()
	var problems := Mods.requirement_problems()
	_listed.clear()
	for i in Mods.discovered.size():
		var from := body.get_child_count()
		body.add_child(_row(i))
		catalogue.add_details(Mods.discovered[i])
		if catalogue.waiting.has(Mods.discovered[i].id):
			add_text(tr("MODS_WAITS") % [Mods.discovered[i].name, catalogue.waiting[Mods.discovered[i].id]], UiStyle.gold)
		var reason: Array = problems.get(Mods.discovered[i].id, [])
		if not reason.is_empty():
			add_text(tr("MODS_REFUSED") % [Mods.discovered[i].name, tr(reason[0]) % reason.slice(1)], UiStyle.gold)
		# What went wrong in it, the checker's words: file and line are for its author.
		for line: String in Mods.problems_of(Mods.discovered[i].id).slice(0, 3):
			add_text(tr("MODS_PROBLEM") % line, UiStyle.gold)
		_listed.append([Mods.discovered[i], body.get_children().slice(from)])
	_none_found = add_text(tr("MODS_SEARCH_NONE"), UiStyle.text_dim)
	_none_found.name = "NoneFound"
	filter()
	if Mods.discovered.all(func(info: ModInfo) -> bool: return info.id == Mods.CORE_ID):
		add_text(tr("MODS_NONE_YET"), UiStyle.text_dim).name = "NoMods"
	var conflicts := Mods.file_conflicts()
	for path: String in conflicts:
		add_text(catalogue.conflict(path, conflicts[path]), UiStyle.gold)
	for clash: Array in Mods.definition_conflicts():
		add_text(tr("MODS_BOTH_CHANGE") % [", ".join(PackedStringArray(clash[2])), clash[0], clash[1]], UiStyle.gold)
	Hooks.emit("mods.page", {"screen": self, "box": body, "buttons": buttons})


## Shows the mods the search field asks for, without building the page again: the field keeps its focus and caret.
func filter() -> void:
	var found := false
	for entry: Array in _listed:
		var shown := catalogue.matches(entry[0])
		found = found or shown
		for control: Control in entry[1]:
			control.visible = shown
	_none_found.visible = not found


func _row(i: int) -> Control:
	var info := Mods.discovered[i]
	var fixed := info.id == Mods.CORE_ID
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var check := CheckBox.new()
	check.button_pressed = info.enabled
	check.disabled = fixed
	check.toggled.connect(func(on: bool) -> void:
		info.enabled = on
		_apply())
	row.add_child(check)

	var label := Label.new()
	label.text = tr("MODS_ROW") % [info.name, info.version,
		info.author if info.author != "" else tr("MODS_NO_AUTHOR"), tr("MODS_SIDE_" + info.side.to_upper())]
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var about := VBoxContainer.new()
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	about.add_theme_constant_override("separation", -2)
	about.add_child(label)
	if not info.tags.is_empty():
		var tags := Label.new()
		tags.name = "Tags_" + info.id
		tags.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tags.text = catalogue.tag_names(info)
		tags.add_theme_font_size_override("font_size", 13)
		tags.add_theme_color_override("font_color", UiStyle.spirit)
		tags.clip_text = true
		tags.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tags.tooltip_text = tags.text
		tags.mouse_filter = Control.MOUSE_FILTER_PASS
		about.add_child(tags)
	row.add_child(about)

	var more := Button.new()
	more.name = "More_" + info.id
	more.text = tr("MODS_MORE").to_upper()
	more.toggle_mode = true
	more.button_pressed = catalogue.open.get(info.id, false)
	more.pressed.connect(func() -> void:
		catalogue.open[info.id] = not catalogue.open.get(info.id, false)
		refresh_later())
	row.add_child(more)

	# core always stays first.
	row.add_child(_move_button("MODS_UP", i, -1, fixed or i <= 1))
	row.add_child(_move_button("MODS_DOWN", i, 1, fixed or i >= Mods.discovered.size() - 1))
	# A mod on a slab of its own, with a stripe that says whether it is on.
	var slab := PanelContainer.new()
	var back := InkBox.make(UiStyle.raised, Vector2(10, 5), Vector2.ZERO, 35)
	back.rough = 1.5
	slab.add_theme_stylebox_override("panel", back)
	var stripe := Panel.new()
	stripe.custom_minimum_size.x = 5.0
	var paint := InkBox.make(UiStyle.spirit if info.enabled else UiStyle.dim, Vector2.ZERO, Vector2(2, 4), 36)
	paint.rough = 1.0
	stripe.add_theme_stylebox_override("panel", paint)
	row.add_child(stripe)
	row.move_child(stripe, 0)
	slab.add_child(row)
	about.modulate.a = 1.0 if info.enabled else 0.6
	return slab


func _move_button(key: String, i: int, step: int, disabled: bool) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.disabled = disabled
	b.pressed.connect(func() -> void:
		var info := Mods.discovered[i]
		Mods.discovered[i] = Mods.discovered[i + step]
		Mods.discovered[i + step] = info
		_apply())
	return b


func _apply() -> void:
	Mods.sort_requirements()
	Mods.save_config()
	refresh_later()


## Builds the page again after what is going on now: the pressed button is one of the controls being rebuilt. The
## focus and the scroll stay where they were.
func refresh_later() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_refresh_pending = false
	var scroll := body.get_parent() as ScrollContainer
	var at := scroll.scroll_vertical
	var focused := get_viewport().gui_get_focus_owner()
	var kept := String(focused.name) if focused and body.is_ancestor_of(focused) else ""
	_refresh()
	var again: Control = body.find_child(kept, true, false) if kept != "" else null
	if again:
		again.grab_focus()
	await get_tree().process_frame
	scroll.scroll_vertical = at


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(Mods.external_dir())
	OS.shell_open(Mods.external_dir())
