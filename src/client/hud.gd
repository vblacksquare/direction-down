class_name Hud
extends CanvasLayer
## In-game HUD, built in code. All text goes through tr() keys.
##
## Layout after Risk of Rain 2, look of smoked glass strips: currency and items top left, time and
## difficulty top right with the minimap under them, team on the left, health bottom left, abilities bottom right.
## In combat (a hit taken, a shot, an ability) the calm parts dim, so health and abilities stand out.

## Seconds after the last combat action that the HUD stays in combat mode.
const COMBAT_HOLD := 4.0
## Opacity of the calm parts (currency, items, time) in combat.
const COMBAT_DIM := 0.38
## A hit only points at the nearest enemy when it is this close (melee range and a margin).
const HIT_RANGE := 12.0

var world: World
var _gold_label: Label
var _items_box: HBoxContainer
var _items_strip: GlassPanel
var _timer_label: Label
var _difficulty_label: Label
var _difficulty_bar: HudWidgets.DifficultyBar
var _minimap: Minimap
var _team_box: VBoxContainer
## peer id -> {box, name, bar}
var _team: Dictionary = {}
var _hp_label: Label
var _hp_max_label: Label
var _barrier_label: Label
var _barrier_row: HBoxContainer
var _effects_label: RichTextLabel
var _hp_bar: HudWidgets.VitalBar
var _mana_bar: HudWidgets.ThinBar
var _mana_label: Label
var _abilities: HBoxContainer
## Movement skills (the strafe), apart from the ability bar.
var _movement: HBoxContainer
## ability id -> AbilitySlot, or MovementGauge for a movement skill
var _slots: Dictionary = {}
var _toasts: VBoxContainer
var _pickup: GlassPanel
var _pickup_icon: Control
var _pickup_name: Label
var _pickup_text: Label
var _pickup_tween: Tween
var _hint: GlassPanel
var _hint_label: Label
var _center: Label
## Outside the playable map: the warning band, its lines and the signal bar.
var _signal_band: GlassPanel
var _signal_title: Label
var _signal_text: Label
var _signal_bar: HudWidgets.ThinBar
var _center_band: GlassPanel
var _hit: HudWidgets.HitIndicator
var _sheet: StatSheet
var _run_over_left := 0.0
## Parts that dim in combat.
var _calm: Array[Control] = []
var _combat_left := 0.0
var _calm_alpha := 1.0
var _last_life := -1.0
## ability id -> charges last frame
var _last_charges: Dictionary = {}


func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_hit = HudWidgets.HitIndicator.new()
	root.add_child(_hit)
	_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Top left: currency and the item strip.
	_gold_label = HudStyle.label(28, 700, HudStyle.GOLD)
	_pin(_gold_label, Control.PRESET_TOP_LEFT, Vector2(28, 14))
	root.add_child(_gold_label)
	_items_strip = GlassPanel.make(GlassPanel.Fade.RIGHT, 0.75, Vector4(8, 6, 60, 6))
	_pin(_items_strip, Control.PRESET_TOP_LEFT, Vector2(20, 58))
	root.add_child(_items_strip)
	_items_box = HBoxContainer.new()
	_items_box.add_theme_constant_override("separation", 4)
	_items_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_items_strip.add_child(_items_box)
	_items_strip.visible = false

	# Top right: run time and difficulty, the minimap under them.
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(right, Control.PRESET_TOP_RIGHT, Vector2(-20, 18), Control.GROW_DIRECTION_BEGIN)
	root.add_child(right)
	var timer_strip := GlassPanel.make(GlassPanel.Fade.LEFT, 0.7, Vector4(70, 6, 12, 10))
	right.add_child(timer_strip)
	var timer_box := VBoxContainer.new()
	timer_box.add_theme_constant_override("separation", 2)
	timer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_strip.add_child(timer_box)
	_timer_label = HudStyle.label(34, 600)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	timer_box.add_child(_timer_label)
	_difficulty_label = HudStyle.caption(12)
	_difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	timer_box.add_child(_difficulty_label)
	_difficulty_bar = HudWidgets.DifficultyBar.new()
	_difficulty_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	timer_box.add_child(_difficulty_bar)
	_minimap = Minimap.new()
	_minimap.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.add_child(_minimap)
	_calm.assign([_gold_label, _items_strip, timer_strip])

	# Left: the other players.
	_team_box = VBoxContainer.new()
	_team_box.add_theme_constant_override("separation", 6)
	_team_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_team_box, Control.PRESET_CENTER_LEFT, Vector2(20, -60))
	root.add_child(_team_box)

	# Bottom left: health, barrier, effects, mana.
	var vitals := GlassPanel.make(GlassPanel.Fade.RIGHT, 0.78, Vector4(12, 8, 60, 10))
	vitals.custom_minimum_size = Vector2(430, 0)
	_pin(vitals, Control.PRESET_BOTTOM_LEFT, Vector2(20, -22), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	root.add_child(vitals)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(vbox)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(row)
	_hp_label = HudStyle.label(34, 700)
	row.add_child(_hp_label)
	_hp_max_label = HudStyle.label(16, 400, HudStyle.DIM)
	_hp_max_label.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_hp_max_label)
	_barrier_row = HBoxContainer.new()
	_barrier_row.add_theme_constant_override("separation", 4)
	_barrier_row.size_flags_vertical = Control.SIZE_SHRINK_END
	_barrier_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_barrier_row)
	var shield := TextureRect.new()
	shield.texture = HudStyle.icon("core", "barrier")
	shield.custom_minimum_size = Vector2(13, 13)
	shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shield.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shield.modulate = HudStyle.BARRIER
	_barrier_row.add_child(shield)
	_barrier_label = HudStyle.label(16, 600, HudStyle.BARRIER)
	_barrier_row.add_child(_barrier_label)
	_effects_label = RichTextLabel.new()
	_effects_label.bbcode_enabled = true
	_effects_label.fit_content = true
	_effects_label.scroll_active = false
	_effects_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_effects_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_effects_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_effects_label.add_theme_font_override("normal_font", HudStyle.font(600))
	_effects_label.add_theme_font_size_override("normal_font_size", 12)
	_effects_label.add_theme_constant_override("shadow_offset_y", 1)
	_effects_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	row.add_child(_effects_label)
	_hp_bar = HudWidgets.VitalBar.new()
	vbox.add_child(_hp_bar)
	var mana_row := HBoxContainer.new()
	mana_row.add_theme_constant_override("separation", 8)
	mana_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(mana_row)
	_mana_bar = HudWidgets.ThinBar.new(HudStyle.MANA, 4)
	_mana_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mana_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mana_row.add_child(_mana_bar)
	_mana_label = HudStyle.label(13, 600, HudStyle.MANA_TEXT)
	mana_row.add_child(_mana_label)

	# Bottom right: abilities.
	_abilities = HBoxContainer.new()
	_abilities.add_theme_constant_override("separation", 10)
	_abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_abilities, Control.PRESET_BOTTOM_RIGHT, Vector2(-24, -22), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_abilities)

	# Bottom centre: the movement skills (the strafe), on their own.
	_movement = HBoxContainer.new()
	_movement.add_theme_constant_override("separation", 18)
	_movement.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_movement, Control.PRESET_CENTER_BOTTOM, Vector2(0, -26), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_movement)

	# Bottom centre, above: the item just picked up.
	_pickup = GlassPanel.make(GlassPanel.Fade.BOTH, 0.62, Vector4(90, 8, 90, 8)).no_line()
	_pin(_pickup, Control.PRESET_CENTER_BOTTOM, Vector2(0, -128), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_pickup)
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 14)
	pick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup.add_child(pick_row)
	_pickup_icon = Control.new()
	_pickup_icon.custom_minimum_size = Vector2(34, 34)
	_pickup_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pickup_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(_pickup_icon)
	var pick_text := VBoxContainer.new()
	pick_text.add_theme_constant_override("separation", 0)
	pick_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(pick_text)
	_pickup_name = HudStyle.caption(17, Color.WHITE, 700)
	pick_text.add_child(_pickup_name)
	_pickup_text = HudStyle.label(14, 400, Color(1, 1, 1, 0.78))
	pick_text.add_child(_pickup_text)
	_pickup.visible = false

	# Top centre: other messages.
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_toasts, Control.PRESET_CENTER_TOP, Vector2(-300, 96))
	_toasts.custom_minimum_size = Vector2(600, 0)
	root.add_child(_toasts)

	var crosshair := Control.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(func() -> void:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			crosshair.draw_line(d * 6.0, d * 13.0, Color(0, 0, 0, 0.5), 4.0)
			crosshair.draw_line(d * 6.0, d * 13.0, Color.WHITE, 2.0)
		crosshair.draw_rect(Rect2(-1, -1, 2, 2), Palette.PLAYER_NEON))
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	root.add_child(crosshair)

	_hint = GlassPanel.make(GlassPanel.Fade.BOTH, 0.6, Vector4(60, 6, 60, 6)).no_line()
	_pin(_hint, Control.PRESET_CENTER, Vector2(0, 44), Control.GROW_DIRECTION_BOTH)
	root.add_child(_hint)
	_hint_label = HudStyle.label(18, 600)
	_hint.add_child(_hint_label)
	_hint.visible = false

	# Big messages (death, pause): a band of glass across the middle.
	_center_band = GlassPanel.make(GlassPanel.Fade.BOTH, 0.55, Vector4(160, 14, 160, 16)).no_line()
	_pin(_center_band, Control.PRESET_CENTER, Vector2(0, -110), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	root.add_child(_center_band)
	_center = HudStyle.caption(30, Color.WHITE, 700)
	_center.custom_minimum_size = Vector2(560, 0)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_band.add_child(_center)
	_center_band.visible = false

	# Outside the map: the connection to the ship fades.
	_signal_band = GlassPanel.make(GlassPanel.Fade.BOTH, 0.6, Vector4(120, 10, 120, 12)).no_line()
	_pin(_signal_band, Control.PRESET_CENTER_TOP, Vector2(0, 150), Control.GROW_DIRECTION_BOTH)
	root.add_child(_signal_band)
	var signal_box := VBoxContainer.new()
	signal_box.add_theme_constant_override("separation", 5)
	signal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signal_band.add_child(signal_box)
	_signal_title = HudStyle.caption(22, Palette.DANGER, 700)
	_signal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	signal_box.add_child(_signal_title)
	_signal_text = HudStyle.label(17, 600)
	_signal_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	signal_box.add_child(_signal_text)
	_signal_bar = HudWidgets.ThinBar.new(Palette.DANGER, 4)
	_signal_bar.custom_minimum_size.x = 260
	signal_box.add_child(_signal_bar)
	_signal_band.visible = false

	_sheet = StatSheet.new()
	root.add_child(_sheet)


func _process(delta: float) -> void:
	if world == null:
		return
	_minimap.world = world
	var t := int(world.run_time)
	_timer_label.text = "%02d:%02d" % [t / 60, t % 60]
	_difficulty_label.text = (tr("HUD_DIFFICULTY") % world.difficulty).to_upper()
	_difficulty_bar.set_difficulty(world.difficulty)
	for c: Dictionary in world.chests.values():
		if c.has("node"):
			Fx.update_chest_cost(c.node, World.chest_cost(c.tier, world.difficulty))
	_update_team()
	var p := world.local_player
	if p == null:
		return
	var max_hp: float = p.stats["max_health"]
	var barrier: float = p.barrier[0] + p.barrier[1] + p.barrier[2]
	_hp_bar.set_values(p.hp, max_hp, barrier, delta)
	_hp_label.text = str(ceili(p.hp))
	_hp_max_label.text = "/ %d" % roundi(max_hp)
	_barrier_row.visible = barrier >= 1.0
	_barrier_label.text = str(roundi(barrier))
	var sheet := Input.is_action_pressed("stat_sheet")
	if sheet and not _sheet.visible:
		_sheet.refresh(p)
	_sheet.visible = sheet
	_mana_bar.set_ratio(p.mana / maxf(p.stats["max_mana"], 1.0))
	_mana_label.text = str(floori(p.mana))
	_gold_label.text = tr("HUD_GOLD") % int(p.gold)
	_update_abilities(p, delta)
	_update_effects(p)
	_update_combat(p, barrier, delta)
	_update_signal(p)
	var chest := world.nearest_closed_chest(p.position, 2.5)
	_hint.visible = not chest.is_empty() and p.alive
	if _hint.visible:
		_hint_label.text = tr("HUD_OPEN_CHEST") % World.chest_cost(chest.tier, world.difficulty)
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
		_center.text = tr("HUD_YOU_DESERTED" if p.death_cause == World.CAUSE_DESERTION else "HUD_YOU_DIED")
	elif _center.text != "":
		_center.text = ""
	_center_band.visible = _center.text != ""


## Outside the map: "connection to the ship lost" with the seconds left before the player is recorded as
## a deserter, and a signal bar that falls with both the time and the distance past the border.
func _update_signal(p: Player) -> void:
	var level := world.level
	var outside := level.distance_outside(p.position)
	_signal_band.visible = outside > 0.0 and p.alive and not world.run_over
	if not _signal_band.visible:
		return
	var limit := float(level.rules.desertion_time)
	var far := float(level.rules.desertion_distance)
	var strength := clampf(1.0 - maxf(p.out_time / limit, outside / far), 0.0, 1.0)
	_signal_title.text = tr("HUD_SIGNAL_LOST").to_upper()
	_signal_text.text = "%s   %s" % [tr("HUD_SIGNAL_RETURN") % ceili(maxf(limit - p.out_time, 0.0)),
		tr("HUD_SIGNAL_STRENGTH") % roundi(strength * 100.0)]
	_signal_bar.set_ratio(strength)


## Combat mode: a hit taken (health or barrier lost), a shot or an ability keeps it on.
## Calm parts dim; a hit also lights the screen edge towards the nearest enemy.
func _update_combat(p: Player, barrier: float, delta: float) -> void:
	var life := p.hp + barrier
	if _last_life >= 0.0 and life < _last_life - 0.01 and p.alive:
		_combat_left = COMBAT_HOLD
		var enemy: Variant = world.bot_find_enemy(p.position)
		if enemy != null and p.position.distance_to(enemy) < HIT_RANGE:
			var fwd := PlayerMotor.aim_dir(p.yaw, 0.0)
			var right := fwd.cross(Vector3.UP)
			var d: Vector3 = enemy - p.position
			_hit.hit(atan2(d.dot(right), d.dot(fwd)))
	_last_life = life
	# Weapons are abilities too, so an attack counts here.
	for id: String in p.ability_state:
		var n: int = p.ability_state[id][0]
		if n < int(_last_charges.get(id, n)):
			_combat_left = COMBAT_HOLD
		_last_charges[id] = n
	_combat_left = maxf(_combat_left - delta, 0.0)
	var target := COMBAT_DIM if _combat_left > 0.0 else 1.0
	# Dims quickly when a fight starts, comes back slowly after it.
	_calm_alpha = move_toward(_calm_alpha, target, delta * (3.0 if target < _calm_alpha else 0.8))
	for c in _calm:
		c.modulate.a = _calm_alpha


## Whether the HUD is in combat mode (for tests).
func in_combat() -> bool:
	return _combat_left > 0.0


func refresh_items() -> void:
	for c in _items_box.get_children():
		c.queue_free()
	var p := world.local_player
	if p == null:
		return
	var shown := Content.visible_items(p.items)
	for item_id: String in shown:
		_items_box.add_child(HudWidgets.ItemIcon.new(Content.items[item_id], shown[item_id]))
	_items_strip.visible = not shown.is_empty()
	_refresh_abilities(p)
	if _sheet.visible:
		_sheet.refresh(p)


## The band at the bottom: the item's icon, name in its rarity colour and the first line of its
## description.
func pickup(def: ItemDef) -> void:
	var p := world.local_player if world else null
	var stacks: int = p.items.get(def.id, 1) if p else 1
	var color := Content.rarity_color(def.rarity)
	for c in _pickup_icon.get_children():
		c.queue_free()
	var icon := HudWidgets.ItemIcon.new(def, 1)
	_pickup_icon.add_child(icon)
	_pickup_name.text = Describe.label(def.name_key, def.id).to_upper()
	_pickup_name.add_theme_color_override("font_color", color)
	var desc := Describe.item(def, stacks).split("\n")[0]
	_pickup_text.text = RegEx.create_from_string("\\[[^\\]]*\\]").sub(desc, "", true)
	_pickup_text.visible = _pickup_text.text != ""
	_pickup.visible = true
	_pickup.modulate.a = 1.0
	if _pickup_tween:
		_pickup_tween.kill()
	_pickup_tween = _pickup.create_tween()
	_pickup_tween.tween_interval(3.0)
	_pickup_tween.tween_property(_pickup, "modulate:a", 0.0, 0.6)
	_pickup_tween.tween_callback(func() -> void: _pickup.visible = false)


func _refresh_abilities(p: Player) -> void:
	for c in _abilities.get_children() + _movement.get_children():
		c.queue_free()
	_slots.clear()
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var slot: Control
		if def.movement:
			slot = HudWidgets.MovementGauge.new(def, AbilityBinds.key_text(id))
			_movement.add_child(slot)
		else:
			slot = HudWidgets.AbilitySlot.new(def, AbilityBinds.key_text(id))
			_abilities.add_child(slot)
		_slots[id] = slot


func _update_abilities(p: Player, delta: float) -> void:
	for id: String in _slots:
		var s: Variant = p.ability_state.get(id)
		if s != null:
			_slots[id].update(s, p.mana, delta)


func _update_effects(p: Player) -> void:
	var parts: Array[String] = []
	var defs := Effects.defs()
	for e: int in p.effects:
		var def := defs[e]
		var stacks := int(p.effects[e][1])
		parts.append("[color=#%s]%s%s[/color]" % [def.color.lightened(0.25).to_html(false), tr(def.name_key).to_upper(),
			" ×%d" % stacks if stacks > 1 else ""])
	var text := "[right]%s[/right]" % "   ".join(parts) if not parts.is_empty() else ""
	if _effects_label.text != text:
		_effects_label.text = text


## The other players: name, a thin health line; grey when dead.
func _update_team() -> void:
	for peer: int in world.players:
		var p: Player = world.players[peer]
		if p == world.local_player:
			continue
		if not _team.has(peer):
			# A neon edge on the left, then the glass with the name and health.
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 0)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var edge := ColorRect.new()
			edge.color = Palette.PLAYER_NEON
			edge.custom_minimum_size = Vector2(2, 0)
			edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(edge)
			var strip := GlassPanel.make(GlassPanel.Fade.RIGHT, 0.6, Vector4(10, 6, 40, 8)).no_line()
			row.add_child(strip)
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 5)
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			strip.add_child(box)
			var name_label := HudStyle.caption(13, Color.WHITE)
			box.add_child(name_label)
			var bar := HudWidgets.ThinBar.new(HudStyle.HP, 3)
			bar.custom_minimum_size.x = 120
			bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			box.add_child(bar)
			_team_box.add_child(row)
			_team[peer] = {"strip": row, "name": name_label, "bar": bar}
		var t: Dictionary = _team[peer]
		(t.name as Label).text = p.player_name.to_upper()
		(t.bar as HudWidgets.ThinBar).set_ratio(p.hp / maxf(p.stats.get("max_health", 100.0), 1.0) if p.alive else 0.0)
		(t.strip as Control).modulate.a = 1.0 if p.alive else 0.45
	for peer: int in _team.keys():
		if not world.players.has(peer):
			(_team[peer].strip as Control).queue_free()
			_team.erase(peer)


func toast(text: String, color: Color = Color.WHITE) -> void:
	var label := HudStyle.label(20, 600, color)
	label.text = text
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
	_center_band.visible = false


## Pins `c` at `offset` from an anchor point; it grows from there in the given directions.
func _pin(c: Control, preset: Control.LayoutPreset, offset: Vector2,
		grow_h: Control.GrowDirection = Control.GROW_DIRECTION_END,
		grow_v: Control.GrowDirection = Control.GROW_DIRECTION_END) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = grow_h
	c.grow_vertical = grow_v
	c.offset_left = offset.x
	c.offset_right = offset.x
	c.offset_top = offset.y
	c.offset_bottom = offset.y
