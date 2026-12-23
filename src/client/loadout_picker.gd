class_name LoadoutPicker
## The starting kit and the skin of a character, under its description in the character selection. What is closed is
## listed too, with what opens it. Nothing is shown for a character that has neither.


## `changed` is called once a choice has been made and saved.
static func add_to(box: VBoxContainer, character: String, stage: MenuStage, changed: Callable = Callable()) -> void:
	_add(box, character, "kit", stage, changed)
	_add(box, character, "skin", stage, changed)


## What the character starts with here: its chosen kit, if that is open, else its usual items.
static func start_items(def: CharacterDef) -> Dictionary:
	var kit := str(Profile.data.loadout.get(def.id, {}).get("kit", ""))
	if Content.kits.has(kit) and Achievements.is_open("kit", kit):
		return (Content.kits[kit] as KitDef).items
	return def.items


## The ids of a kind there are for the character.
static func choices(character: String, kind: String) -> Array:
	if kind == "kit":
		return Content.kits.values().filter(func(d: KitDef) -> bool: return d.character == character).map(
			func(d: KitDef) -> String: return d.id)
	return Content.skins.values().filter(func(d: SkinDef) -> bool: return d.fits(character)).map(
		func(d: SkinDef) -> String: return d.id)


static func _add(box: VBoxContainer, character: String, kind: String, stage: MenuStage, changed: Callable) -> void:
	var ids := choices(character, kind)
	if ids.is_empty():
		return
	var registry: Dictionary = Content.get(Unlocks.REGISTRIES[kind])
	var label := HudStyle.label(15, 400, UiStyle.text_dim)
	label.text = Describe.t("SELECT_" + kind.to_upper())
	box.add_child(label)
	var choice := OptionButton.new()
	choice.name = kind.capitalize()
	choice.fit_to_longest_item = false
	choice.add_item(Describe.t("SELECT_%s_USUAL" % kind.to_upper()))
	var note := HudStyle.label(13, 400, UiStyle.text_dim)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var chosen := str(Profile.data.loadout.get(character, {}).get(kind, ""))
	for i in ids.size():
		var def: Object = registry[ids[i]]
		var text := Describe.label(def.name_key, def.id)
		var open := Achievements.is_open(kind, ids[i])
		choice.add_item(text if open else Describe.t("SELECT_CLOSED") % text)
		choice.set_item_disabled(i + 1, not open)
		if not open:
			var giver := Unlocks.givers(kind, ids[i])[0]
			choice.set_item_tooltip(i + 1, Describe.label(giver.desc_key, giver.id))
		elif ids[i] == chosen:
			choice.select(i + 1)
	_describe(note, kind, "" if choice.selected <= 0 else str(ids[choice.selected - 1]))
	choice.item_selected.connect(func(at: int) -> void:
		var id := "" if at == 0 else str(ids[at - 1])
		var loadout: Dictionary = Profile.data.loadout.get(character, {})
		var kit := id if kind == "kit" else str(loadout.get("kit", ""))
		var skin := id if kind == "skin" else str(loadout.get("skin", ""))
		Profile.set_loadout(character, kit, skin)
		_describe(note, kind, id)
		if kind == "skin" and stage:
			stage.dress(Achievements.skin_of(character))
		Achievements.send_claim()
		if changed.is_valid():
			changed.call())
	box.add_child(choice)
	box.add_child(note)


static func _describe(note: Label, kind: String, id: String) -> void:
	note.text = ""
	if kind == "kit" and Content.kits.has(id):
		note.text = Describe.label((Content.kits[id] as KitDef).desc_key, id)
	note.visible = note.text != ""
