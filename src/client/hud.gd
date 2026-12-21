class_name Hud
extends CanvasLayer
## In-game HUD, built in code. All text goes through tr() keys.

var world: World
var _hp_bar: ProgressBar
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


func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bottom_left := VBoxContainer.new()
	UiUtil.place(bottom_left, Control.PRESET_BOTTOM_LEFT, Vector2(24, -96))
	bottom_left.custom_minimum_size = Vector2(320, 0)
	root.add_child(bottom_left)
	_hp_bar = _bar(Color(0.85, 0.15, 0.2), 22)
	bottom_left.add_child(_hp_bar)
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
	_hp_label.text = "%d / %d" % [ceili(p.hp), roundi(p.stats["max_health"])]
	_mana_bar.max_value = maxf(p.stats["max_mana"], 1.0)
	_mana_bar.value = p.mana
	_gold_label.text = tr("HUD_GOLD") % int(p.gold)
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
		label.tooltip_text = tr(def.desc_key) if def else ""
		_items_box.add_child(label)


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
