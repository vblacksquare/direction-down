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
	build("ACHIEVEMENTS_TITLE")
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
		first.grab_focus.call_deferred()
	Hooks.emit("achievements.page", {"screen": self, "box": body, "profile": data})


## One achievement. A button, so that the list is walked with the keys and a gamepad too.
func _row(def: AchievementDef, data: Dictionary, earned: bool) -> Button:
	var row := Button.new()
	row.name = def.id
	row.text = text_of(def, data, earned)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.card(row)
	row.add_theme_font_size_override("font_size", 16)
	row.add_theme_color_override("font_color", UiStyle.spirit if earned else UiStyle.text)
	return row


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
