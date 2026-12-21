class_name Hud
extends CanvasLayer
## In-game HUD, built in code. All text goes through tr() keys.

var world: World
var _hp_bar: ProgressBar
## Barrier drawn over the health bar, on the same scale.
var _barrier_bar: ProgressBar
var _hp_label: Label
var _mana_bar: ProgressBar
var _gold_label: Label
var _timer_label: Label
var _difficulty_label: Label
var _items_box: VBoxContainer
var _toasts: VBoxContainer
var _center: Label
var _hint: Label
var _run_over_left := 0.0
var _abilities: HFlowContainer
## ability id -> {state, panel, fill}
var _slots: Dictionary = {}
var _effects_label: RichTextLabel
var _sheet: StatSheet


func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bottom_left := VBoxContainer.new()
	UiUtil.place(bottom_left, Control.PRESET_BOTTOM_LEFT, Vector2(24, -124))
	bottom_left.custom_minimum_size = Vector2(320, 0)
	root.add_child(bottom_left)
	_effects_label = RichTextLabel.new()
	_effects_label.bbcode_enabled = true
	_effects_label.fit_content = true
	_effects_label.scroll_active = false
	_effects_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_effects_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects_label.add_theme_constant_override("outline_size", 6)
	_effects_label.add_theme_color_override("font_outline_color", Color.BLACK)
	bottom_left.add_child(_effects_label)
	_hp_bar = _bar(Color(0.85, 0.15, 0.2), 22)
	bottom_left.add_child(_hp_bar)
	_barrier_bar = _bar(Color(0.85, 0.95, 1.0, 0.55), 22)
	_barrier_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_hp_bar.add_child(_barrier_bar)
	_barrier_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_label = Label.new()
	_hp_bar.add_child(_hp_label)
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mana_bar = _bar(Color(0.2, 0.55, 1.0), 12)
	bottom_left.add_child(_mana_bar)

	_gold_label = _label(28)
	UiUtil.place(_gold_label, Control.PRESET_BOTTOM_RIGHT, Vector2(-160, -70))
	_gold_label.modulate = Color(1.0, 0.85, 0.3)
	root.add_child(_gold_label)

	# Bottom centre ability row; wraps into more rows that grow upwards.
	_abilities = HFlowContainer.new()
	_abilities.alignment = FlowContainer.ALIGNMENT_CENTER
	_abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_abilities.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_abilities.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_abilities.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_abilities.offset_left = -260.0
	_abilities.offset_right = 260.0
	_abilities.offset_top = -20.0
	_abilities.offset_bottom = -20.0
	root.add_child(_abilities)

	var top_right := VBoxContainer.new()
	UiUtil.place(top_right, Control.PRESET_TOP_RIGHT, Vector2(-260, 20))
	top_right.custom_minimum_size = Vector2(240, 0)
	root.add_child(top_right)
	_timer_label = _label(30)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_right.add_child(_timer_label)
	_difficulty_label = _label(16)
	_difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_right.add_child(_difficulty_label)
	_items_box = VBoxContainer.new()
	top_right.add_child(_items_box)

	_toasts = VBoxContainer.new()
	UiUtil.place(_toasts, Control.PRESET_CENTER_TOP, Vector2(-300, 80))
	_toasts.custom_minimum_size = Vector2(600, 0)
	root.add_child(_toasts)

	var crosshair := _label(22)
	crosshair.text = "+"
	UiUtil.place(crosshair, Control.PRESET_CENTER, Vector2(-7, -16))
	crosshair.modulate = Palette.PLAYER_NEON
	root.add_child(crosshair)

	_hint = _label(18)
	UiUtil.place(_hint, Control.PRESET_CENTER, Vector2(-150, 40))
	_hint.custom_minimum_size = Vector2(300, 0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_hint)

	_center = _label(40)
	UiUtil.place(_center, Control.PRESET_CENTER, Vector2(-400, -120))
	_center.custom_minimum_size = Vector2(800, 0)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_center)

	_sheet = StatSheet.new()
	root.add_child(_sheet)


func _process(delta: float) -> void:
	if world == null:
		return
	var t := int(world.run_time)
	_timer_label.text = "%02d:%02d" % [t / 60, t % 60]
	_difficulty_label.text = tr("HUD_DIFFICULTY") % world.difficulty
	for c: Dictionary in world.chests.values():
		if c.has("node"):
			Fx.update_chest_cost(c.node, World.chest_cost(c.tier, world.difficulty))
	var p := world.local_player
	if p == null:
		return
	_hp_bar.max_value = p.stats["max_health"]
	_hp_bar.value = p.hp
	var barrier: float = p.barrier[0] + p.barrier[1] + p.barrier[2]
	_barrier_bar.max_value = p.stats["max_health"]
	_barrier_bar.value = barrier
	_hp_label.text = "%d / %d" % [ceili(p.hp), roundi(p.stats["max_health"])]
	if barrier >= 1.0:
		_hp_label.text += "  " + tr("HUD_BARRIER") % roundi(barrier)
	var sheet := Input.is_action_pressed("stat_sheet")
	if sheet and not _sheet.visible:
		_sheet.refresh(p)
	_sheet.visible = sheet
	_mana_bar.max_value = maxf(p.stats["max_mana"], 1.0)
	_mana_bar.value = p.mana
	_gold_label.text = tr("HUD_GOLD") % int(p.gold)
	_update_abilities(p)
	_update_effects(p)
	var chest := world.nearest_closed_chest(p.position, 2.5)
	_hint.text = "" if chest.is_empty() or not p.alive else tr("HUD_OPEN_CHEST") % World.chest_cost(chest.tier, world.difficulty)
	if world.run_over and not world.paused:
		_run_over_left = maxf(_run_over_left - delta, 0.0)
	if world.paused:
		if world.resume_in > 0.0:
			_center.text = tr("HUD_RESUMING") % [ceili(world.resume_in), world.pause_by]
		else:
			var key := "HUD_PAUSED_DISCONNECT" if world.pause_disconnect else "HUD_PAUSED_BY"
			_center.text = "%s\n%s" % [tr(key) % world.pause_by, tr("HUD_PAUSE_HINT")]
	elif world.run_over:
		_center.text = tr("HUD_ALL_DEAD") % ceili(_run_over_left)
	elif not p.alive:
		_center.text = tr("HUD_YOU_DIED")
	elif _center.text != "":
		_center.text = ""


func refresh_items() -> void:
	for c in _items_box.get_children():
		c.queue_free()
	var p := world.local_player
	if p == null:
		return
	for item_id in p.items:
		var def: ItemDef = Content.items.get(item_id)
		var label := _label(16)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.text = "%s ×%d" % [tr(def.name_key) if def else item_id, p.items[item_id]]
		label.modulate = Content.rarity_color(def.rarity) if def else Color.GRAY
		_items_box.add_child(label)
	_refresh_abilities(p)
	if _sheet.visible:
		_sheet.refresh(p)


func _refresh_abilities(p: Player) -> void:
	for c in _abilities.get_children():
		c.queue_free()
	_slots.clear()
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(124, 68)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.0, 0.0, 0.0, 0.6)
		style.border_color = def.color
		style.set_border_width_all(2)
		style.set_content_margin_all(4)
		panel.add_theme_stylebox_override("panel", style)
		# Recharge fill behind the labels: rises from the bottom as the next charge comes back.
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(holder)
		var fill := ColorRect.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.color = Color(def.color, 0.3)
		holder.add_child(fill)
		fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fill.anchor_top = 1.0
		var box := VBoxContainer.new()
		panel.add_child(box)
		var title := _label(18)
		title.text = "[%s]" % AbilityBinds.key_text(id)
		var name_label := _label(12)
		name_label.text = tr(def.name_key)
		name_label.clip_text = true
		var state := _label(12)
		for label: Label in [title, name_label, state]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(label)
		_abilities.add_child(panel)
		_slots[id] = {"state": state, "panel": panel, "fill": fill}


func _update_abilities(p: Player) -> void:
	for id: String in _slots:
		var s: Variant = p.ability_state.get(id)
		if s == null:
			continue
		var def: AbilityDef = Content.abilities[id]
		var text := tr("HUD_ABILITY_COST") % roundi(def.mana_cost)
		if s[2] > 1:
			text += "  ×%d" % s[0]
		if s[1] > 0.0:
			text += "  " + tr("HUD_ABILITY_COOLDOWN") % s[1]
		_slots[id].state.text = text
		# Fill: how much of the next charge is back (none while all charges are there).
		var done := 1.0 - clampf(float(s[1]) / def.cooldown, 0.0, 1.0) if s[0] < s[2] else 0.0
		(_slots[id].fill as ColorRect).anchor_top = 1.0 - done
		# Grey: no charges; blue: a charge but not enough mana.
		var tint := Color.WHITE
		if s[0] == 0:
			tint = Color(0.5, 0.5, 0.5)
		elif p.mana < def.mana_cost:
			tint = Color(0.45, 0.6, 1.0)
		_slots[id].panel.modulate = tint


func _update_effects(p: Player) -> void:
	var parts: Array[String] = []
	var defs := Effects.defs()
	for e: int in p.effects:
		var def := defs[e]
		var stacks := int(p.effects[e][1])
		parts.append("[color=#%s]%s%s[/color]" % [def.color.to_html(false), tr(def.name_key),
			" ×%d" % stacks if stacks > 1 else ""])
	var text := "  ".join(parts)
	if _effects_label.text != text:
		_effects_label.text = text


func toast(text: String, color: Color = Color.WHITE) -> void:
	var label := _label(20)
	label.text = text
	label.modulate = color
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toasts.add_child(label)
	var tw := label.create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(label, "modulate:a", 0.0, 0.5)
	tw.tween_callback(label.queue_free)


func show_run_over(_won: bool, delay: float) -> void:
	_run_over_left = delay


func hide_center() -> void:
	_center.text = ""


func _bar(color: Color, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(320, height)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	return bar


func _label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
