class_name UnlockList
extends VBoxContainer
## The end screen's "earned in this run", kept up to date: the run's record may arrive after the screen is shown.

var _shown := -1


func _process(_delta: float) -> void:
	if _shown == Achievements.run_earned.size():
		return
	_shown = Achievements.run_earned.size()
	Modal.clear(self)
	for id: String in Achievements.run_earned:
		var def: AchievementDef = Content.achievements.get(id)
		if def == null:
			continue
		var text := "%s: %s" % [Describe.t("ACHIEVEMENT_EARNED"), Describe.label(def.name_key, id)]
		var opens := Achievements.rewards_text(def)
		var label := HudStyle.label(17, 400, UiStyle.spirit)
		label.text = text if opens == "" else "%s. %s" % [text, opens]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(label)
