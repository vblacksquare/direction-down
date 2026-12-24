class_name AchievementsScreen
extends Modal
## The achievements page: what there is to earn, how far it has come and what it opens. Secret ones are only counted
## until they are earned. Mods add to it through "achievements.page".


func _ready() -> void:
	Relang.watch(self, func() -> void:
		Modal.clear(self)
		_fill())
	_fill()


func _fill() -> void:
	build("ACHIEVEMENTS_TITLE", 820.0)
	add_button("ACHIEVEMENTS_BACK", queue_free)
	var data := Profile.snapshot()
	var defs := Achievements.all()
	var done := defs.filter(func(d: AchievementDef) -> bool: return data.unlocks.has(d.id))
	add_text(tr("ACHIEVEMENTS_COUNT") % [done.size(), defs.size()], UiStyle.text_dim)
	if Achievements.override != "":
		add_text(tr("ACHIEVEMENTS_OVERRIDE_" + Achievements.override.to_upper()), UiStyle.gold)
	var hidden := 0
	var first: Button
	for def: AchievementDef in defs:
		var earned: bool = data.unlocks.has(def.id)
		if def.secret and not earned:
			hidden += 1
			continue
		var row := _row(def, data, earned)
		body.add_child(row)
		if first == null:
			first = row
	if hidden > 0:
		add_text(tr("ACHIEVEMENTS_SECRET") % hidden, UiStyle.text_dim)
	var scroll := body.get_parent() as ScrollContainer
	if scroll:
		scroll.follow_focus = true
	if first:
		_open_at_top.call_deferred(first, scroll)
	Hooks.emit("achievements.page", {"screen": self, "box": body, "profile": data})
	UiMotion.cascade(body)


## The keys start at the first row. The rows find their height over the next frames, and a list that follows the
## focus would be left scrolled past them.
func _open_at_top(first: Button, scroll: ScrollContainer) -> void:
	first.grab_focus()
	for i in 3:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if scroll:
		scroll.scroll_vertical = 0


## One achievement. A button, so that the list is walked with the keys and a gamepad too: what it is on the left, how
## far it has come on the right.
func _row(def: AchievementDef, data: Dictionary, earned: bool) -> Button:
	var row := Button.new()
	row.name = def.id
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.card(row)
	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 14)
	row.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	content.offset_left = 16.0
	content.offset_right = -18.0
	content.offset_top = 8.0
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	content.add_child(words)
	var title := HudStyle.caption(21, UiStyle.spirit if earned else UiStyle.bone)
	title.text = Describe.label(def.name_key, def.id).to_upper()
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(title)
	words.add_child(_words(Describe.label(def.desc_key, def.id), 15, UiStyle.text if earned else UiStyle.text_dim))
	var opens := Achievements.rewards_text(def)
	if opens != "":
		words.add_child(_words(opens, 14, UiStyle.gold if earned else UiStyle.gold.darkened(0.25)))
	var side := VBoxContainer.new()
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.custom_minimum_size.x = 120.0
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(side)
	var state := HudStyle.caption(18, UiStyle.spirit if earned else UiStyle.text_dim)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(state)
	if earned:
		state.text = Describe.t("ACHIEVEMENT_DONE").to_upper()
	elif def.goal > 1.0:
		var so_far := mini(int(Achievements.progress(def, data)), int(def.goal))
		state.text = "%d / %d" % [so_far, int(def.goal)]
		side.add_child(_bar(so_far / def.goal))
	# A button does not grow with what is in it: the row asks for the height its words need at its width.
	var fit := func() -> void:
		# Not before it has its width: wrapped text of no width is as high as a column of letters, and the list would
		# scroll itself away from its top.
		if content.size.x < 200.0:
			return
		var tall := content.get_combined_minimum_size().y + 16.0
		if not is_equal_approx(row.custom_minimum_size.y, tall):
			row.custom_minimum_size.y = tall
	content.minimum_size_changed.connect(fit)
	content.resized.connect(fit)
	return row


func _words(text: String, size_px: int, color: Color) -> Label:
	var label := HudStyle.label(size_px, 400, color)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## A stroke of ink filled as far as `done` (0..1) has come.
func _bar(done: float) -> Control:
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(120, 8)
	bar.draw.connect(func() -> void:
		Ink.paint_stroke(bar.get_canvas_item(), Rect2(0, 1, bar.size.x, 6), UiStyle.track, 0.0, 1.0, true, 51)
		if done > 0.0:
			Ink.paint_stroke(bar.get_canvas_item(), Rect2(0, 1, maxf(bar.size.x * done, 8.0), 6), UiStyle.spirit, 0.0,
				1.0, true, 52))
	return bar


static func text_of(def: AchievementDef, data: Dictionary, earned: bool) -> String:
	var head := Describe.label(def.name_key, def.id)
	if earned:
		head += " — " + Describe.t("ACHIEVEMENT_DONE")
	elif def.goal > 1.0:
		head += " — %d / %d" % [mini(int(Achievements.progress(def, data)), int(def.goal)), int(def.goal)]
	var lines: PackedStringArray = [head, Describe.label(def.desc_key, def.id)]
	var opens := Achievements.rewards_text(def)
	if opens != "":
		lines.append(opens)
	return "\n".join(lines)
