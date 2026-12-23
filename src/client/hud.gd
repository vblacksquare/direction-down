class_name Hud
extends CanvasLayer
## In-game HUD, built in code. All text goes through tr() keys.
##
## Layout after Risk of Rain 2, look of torn slabs of ink (Ink): currency and items top left, time and
## difficulty top right with the minimap under them, team on the left, health bottom left, abilities bottom right.
## In combat (a hit taken, a shot, an ability) the calm parts dim, so health and abilities stand out.

## Seconds after the last combat action that the HUD stays in combat mode.
const COMBAT_HOLD := 4.0
## Opacity of the calm parts (currency, items, time) in combat.
const COMBAT_DIM := 0.38
## A hit only points at the nearest enemy when it is this close (melee range and a margin).
const HIT_RANGE := 12.0
## Size of the boss's health between the panels of the open sheet.
const BOSS_BAR_SHRUNK := 0.62

var world: World
var _gold_label: Label
var _items_box: HFlowContainer
var _timer_label: Label
var _difficulty_label: Label
var _difficulty_bar: HudWidgets.DifficultyBar
var _minimap: Minimap
var _boss_bar: BossBar
var _evacuation_bar: EvacuationBar
var _elite_tag: EliteTag
## Under all of the HUD.
var enemy_bars: EnemyBars
var _team_box: VBoxContainer
## peer id -> {box, name, bar}
var _team: Dictionary = {}
var _hp_label: Label
var _hp_max_label: Label
var _barrier_label: Label
var _effects_label: RichTextLabel
var _hp_bar: HudWidgets.VitalBar
var _mana_bar: HudWidgets.ThinBar
var _mana_label: Label
var _abilities: HFlowContainer
var _charge: HudWidgets.ChargeArc
## Movement skills (the strafe), apart from the ability bar.
var _movement: HBoxContainer
## ability id -> AbilitySlot, or MovementGauge for a movement skill
var _slots: Dictionary = {}
## Inborn skills that work by themselves, on the ability bar before the special.
var _passives: GridContainer
## What of the HUD can be pointed at -> func() -> Dictionary, its tip (HoverTip).
var _tips: Dictionary = {}
var _toasts: VBoxContainer
var _pickup: InkPanel
var _pickup_icon: Control
var _pickup_name: Label
var _pickup_text: Label
var _pickup_tween: Tween
var _hint: InkPanel
var _hint_label: Label
## Under the hint: how far the teammate at the player's feet is revived.
var _hint_bar: HudWidgets.ThinBar
var _center: Label
var _center_band: InkPanel
var _hit: HudWidgets.HitIndicator
## The mark round the crosshair when the local player's hit lands.
var hit_marker: HitMarker
var _sheet: StatSheet
var _tip: HoverTip
## The open sheet or the held key of the cursor took the mouse from the game and gives it back afterwards.
var _freed_mouse := false
## Hidden while the sheet is open: its panels take their place and say the same.
var _covered: Array[Control] = []
## What a player sees of the watched teammate while not alive, instead of their own vitals.
var spectator_panel: SpectatorPanel
## The parts that show the local player's own body, hidden while spectating.
var _own: Array[Control] = []
## The end of the run, over everything else of the HUD.
var run_screen: RunSummaryScreen
## The in-game menu is open (set by the entry point): the mouse stays free for it.
var menu_open := false
## The console is open: the keys and the mouse are its.
var console_open := false
## Parts that dim in combat.
var _calm: Array[Control] = []
var _combat_left := 0.0
var _calm_alpha := 1.0
var _last_life := -1.0
## ability id -> charges last frame
var _last_charges: Dictionary = {}
## name -> HudPart
var _parts: Dictionary = {}
var _root: Control
## Out of sight: the controls a mod has replaced.
var _stash: Control


func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root = root
	_stash = Control.new()
	_stash.visible = false
	add_child(_stash)

	enemy_bars = EnemyBars.new()
	root.add_child(enemy_bars)
	enemy_bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_hit = HudWidgets.HitIndicator.new()
	root.add_child(_hit)
	_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Top left: currency and the item strip.
	var gold := InkPanel.make(Vector4(28, 0, 44, 2), Vector2(0, 14), 1, Vector4(40, 0, 0, 0))
	gold.custom_minimum_size = Vector2(190, 0)
	_pin(gold, Control.PRESET_TOP_LEFT, Vector2(0, 16))
	root.add_child(gold)
	_gold_label = HudStyle.caption(30)
	gold.add_child(_gold_label)
	# Four to a row: a longer one would run under the boss's health.
	_items_box = HFlowContainer.new()
	_items_box.custom_minimum_size = Vector2(4 * HudWidgets.ItemIcon.SIDE + 3 * 5, 0)
	_items_box.add_theme_constant_override("h_separation", 5)
	_items_box.add_theme_constant_override("v_separation", 5)
	_items_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_items_box, Control.PRESET_TOP_LEFT, Vector2(26, 66))
	root.add_child(_items_box)

	# Top right: difficulty and run time, the minimap under them.
	var timer_strip := InkPanel.make(Vector4(38, 0, 26, 2), Vector2(18, 0), 2, Vector4(0, 0, 40, 0))
	_pin(timer_strip, Control.PRESET_TOP_RIGHT, Vector2(0, 16), Control.GROW_DIRECTION_BEGIN)
	root.add_child(timer_strip)
	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 18)
	timer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_strip.add_child(timer_row)
	var danger := VBoxContainer.new()
	danger.alignment = BoxContainer.ALIGNMENT_CENTER
	danger.add_theme_constant_override("separation", 0)
	danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_row.add_child(danger)
	_difficulty_label = HudStyle.caption(18, UiStyle.dim)
	danger.add_child(_difficulty_label)
	_difficulty_bar = HudWidgets.DifficultyBar.new()
	danger.add_child(_difficulty_bar)
	_timer_label = HudStyle.caption(48)
	timer_row.add_child(_timer_label)
	_minimap = Minimap.new()
	_pin(_minimap, Control.PRESET_TOP_RIGHT, Vector2(-24, 92), Control.GROW_DIRECTION_BEGIN)
	root.add_child(_minimap)
	_calm.assign([gold, _items_box, timer_strip])

	# Left: the other players.
	_team_box = VBoxContainer.new()
	_team_box.add_theme_constant_override("separation", 6)
	_team_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_team_box, Control.PRESET_CENTER_LEFT, Vector2(0, -60))
	root.add_child(_team_box)

	_covered.assign([gold, _items_box, timer_strip, _team_box])

	# Bottom left: health, barrier, effects, mana.
	var vitals := InkPanel.make(Vector4(28, 4, 64, 8), Vector2(0, 56), 3, Vector4(40, 0, 0, 0))
	vitals.custom_minimum_size = Vector2(440, 0)
	_pin(vitals, Control.PRESET_BOTTOM_LEFT, Vector2(0, -24), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	root.add_child(vitals)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(row)
	_hp_label = HudStyle.caption(72)
	row.add_child(_hp_label)
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vbox)
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 10)
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(facts)
	_hp_max_label = HudStyle.caption(18, UiStyle.dim)
	facts.add_child(_hp_max_label)
	_barrier_label = HudStyle.caption(18, UiStyle.barrier)
	facts.add_child(_barrier_label)
	_effects_label = RichTextLabel.new()
	_effects_label.bbcode_enabled = true
	_effects_label.fit_content = true
	_effects_label.scroll_active = false
	_effects_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_effects_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_effects_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_effects_label.add_theme_font_override("normal_font", HudStyle.display())
	_effects_label.add_theme_font_size_override("normal_font_size", 17)
	facts.add_child(_effects_label)
	_covered.append(_effects_label)
	_hp_bar = HudWidgets.VitalBar.new()
	vbox.add_child(_hp_bar)
	var mana_row := HBoxContainer.new()
	mana_row.add_theme_constant_override("separation", 8)
	mana_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(mana_row)
	_mana_bar = HudWidgets.ThinBar.new(UiStyle.mana, 9)
	_mana_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mana_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mana_row.add_child(_mana_bar)
	_mana_label = HudStyle.caption(18, UiStyle.mana)
	mana_row.add_child(_mana_label)

	# Bottom right: abilities, five to a row, further rows above (a mod may add any number).
	_abilities = HFlowContainer.new()
	_abilities.custom_minimum_size = Vector2(5 * HudWidgets.AbilitySlot.SIZE + 4 * 10, 0)
	_abilities.alignment = FlowContainer.ALIGNMENT_END
	_abilities.reverse_fill = true
	_abilities.add_theme_constant_override("h_separation", 10)
	_abilities.add_theme_constant_override("v_separation", 10)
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
	_pickup = InkPanel.make(Vector4(34, 8, 42, 8), Vector2(14, 14), 4)
	_pin(_pickup, Control.PRESET_CENTER_BOTTOM, Vector2(0, -128), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_pickup)
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 14)
	pick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup.add_child(pick_row)
	_pickup_icon = Control.new()
	_pickup_icon.custom_minimum_size = Vector2(36, 36)
	_pickup_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pickup_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(_pickup_icon)
	var pick_text := VBoxContainer.new()
	pick_text.add_theme_constant_override("separation", 0)
	pick_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(pick_text)
	_pickup_name = HudStyle.caption(21)
	pick_text.add_child(_pickup_name)
	_pickup_text = HudStyle.label(15, 400, Color(UiStyle.bone, 0.8))
	pick_text.add_child(_pickup_text)
	_pickup.visible = false

	# Top centre: the boss's health.
	_boss_bar = BossBar.new()
	_pin(_boss_bar, Control.PRESET_CENTER_TOP, Vector2(0, 12), Control.GROW_DIRECTION_BOTH)
	root.add_child(_boss_bar)
	# In its place once the boss is dead: the way off the planet.
	_evacuation_bar = EvacuationBar.new()
	_pin(_evacuation_bar, Control.PRESET_CENTER_TOP, Vector2(0, 12), Control.GROW_DIRECTION_BOTH)
	root.add_child(_evacuation_bar)

	# Top centre: other messages.
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_toasts, Control.PRESET_CENTER_TOP, Vector2(-300, 96))
	_toasts.custom_minimum_size = Vector2(600, 0)
	root.add_child(_toasts)

	var crosshair := Control.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := Control.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.draw.connect(func() -> void:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			lines.draw_line(d * 6.0, d * 13.0, Color(0, 0, 0, 0.5), 4.0)
			lines.draw_line(d * 6.0, d * 13.0, UiStyle.bone, 2.0))
	crosshair.add_child(lines)
	_charge = HudWidgets.ChargeArc.new()
	crosshair.add_child(_charge)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	root.add_child(crosshair)
	hit_marker = HitMarker.new()
	crosshair.add_child(hit_marker)

	_elite_tag = EliteTag.new()
	root.add_child(_elite_tag)

	_hint = InkPanel.make(Vector4(26, 2, 26, 4), Vector2(10, 10), 5)
	_pin(_hint, Control.PRESET_CENTER, Vector2(0, 44), Control.GROW_DIRECTION_BOTH)
	root.add_child(_hint)
	_hint_label = HudStyle.caption(21)
	var hint_box := VBoxContainer.new()
	hint_box.add_theme_constant_override("separation", 2)
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(hint_box)
	hint_box.add_child(_hint_label)
	_hint_bar = HudWidgets.ThinBar.new(UiStyle.spirit, 8)
	hint_box.add_child(_hint_bar)
	_hint.visible = false

	# Big messages (death, pause): a slab of ink across the middle.
	_center_band = InkPanel.make(Vector4(80, 12, 80, 16), Vector2(40, 40), 6)
	_pin(_center_band, Control.PRESET_CENTER, Vector2(0, -110), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	root.add_child(_center_band)
	_center = HudStyle.caption(38)
	_center.custom_minimum_size = Vector2(560, 0)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_band.add_child(_center)
	_center_band.visible = false

	spectator_panel = SpectatorPanel.new()
	_pin(spectator_panel, Control.PRESET_CENTER_BOTTOM, Vector2(0, -24), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(spectator_panel)
	_own.assign([vitals, _abilities, _movement, crosshair])

	_sheet = StatSheet.new()
	_sheet.drop_requested.connect(func(item_id: String) -> void: world.request_drop(item_id))
	root.add_child(_sheet)
	_tip = HoverTip.new()
	root.add_child(_tip)

	run_screen = RunSummaryScreen.new()
	root.add_child(run_screen)
	run_screen.restart_pressed.connect(func() -> void: world.request_restart())
	run_screen.lobby_pressed.connect(func() -> void: world.request_lobby())
	run_screen.menu_pressed.connect(func() -> void: world.leave_requested.emit())

	_part("enemy_bars", enemy_bars)
	_part("damage_indicator", _hit)
	_part("gold", gold)
	_part("items", _items_box)
	_part("timer", timer_strip)
	_part("difficulty", danger, "timer")
	_part("time", _timer_label, "timer")
	_part("minimap", _minimap)
	_part("team", _team_box)
	_part("vitals", vitals)
	_part("health_number", _hp_label, "vitals")
	_part("health_max", _hp_max_label, "vitals")
	_part("barrier", _barrier_label, "vitals")
	_part("effects", _effects_label, "vitals")
	_part("health_bar", _hp_bar, "vitals")
	_part("mana", mana_row, "vitals")
	_part("abilities", _abilities)
	_part("movement", _movement)
	_part("pickup", _pickup)
	_part("boss_bar", _boss_bar)
	_part("evacuation_bar", _evacuation_bar)
	_part("toasts", _toasts)
	_part("crosshair", lines, "", crosshair)
	_part("charge", _charge, "", crosshair)
	_part("hit_marker", hit_marker, "", crosshair)
	_part("elite_tag", _elite_tag)
	_part("hint", _hint)
	_part("center", _center_band)
	_part("spectator", spectator_panel)


## `block`: the part it sits in, "" for none; `outer`: the same as a control that is no part.
func _part(part_name: String, control: Control, block: String = "", outer: Control = null) -> void:
	control.name = part_name.to_pascal_case()
	if block != "":
		outer = (_parts[block] as HudPart).control
	_parts[part_name] = HudPart.new(control, _root, _stash, _sheet, outer)


## A part of the HUD by its name (part_names(), docs/modding.md), to hide, move, restyle or replace; null for a name
## there is no part of.
func part(part_name: String) -> HudPart:
	if not _parts.has(part_name):
		Mods.report("hud: no part \"%s\"%s" % [part_name, ModCheck.hint(part_name, _parts.keys())])
	return _parts.get(part_name)


func part_names() -> PackedStringArray:
	return PackedStringArray(_parts.keys())


func _process(delta: float) -> void:
	if world == null:
		return
	_update(delta)
	for p: HudPart in _parts.values():
		p.sync()


func _update(delta: float) -> void:
	_minimap.world = world
	var t := int(world.run_time)
	_timer_label.text = "%02d:%02d" % [t / 60, t % 60]
	_difficulty_label.text = (tr("HUD_DIFFICULTY") % world.difficulty).to_upper()
	_difficulty_bar.set_difficulty(world.difficulty)
	for o: Dictionary in world.objects.list.values():
		if o.has("node"):
			MapObjectView.update_cost(o.node, world.objects.cost_of(o))
	_update_team()
	enemy_bars.update(world, delta)
	_elite_tag.update(world, enemy_bars)
	if world.boss_view:
		_boss_bar.update(world.boss_view.state, world.enemy_view)
	var p := world.local_player
	if p == null:
		return
	var max_hp: float = p.stats["max_health"]
	var barrier: float = p.barrier[0] + p.barrier[1] + p.barrier[2]
	_hp_bar.set_values(p.hp, max_hp, barrier, delta)
	_hp_label.text = str(ceili(p.hp))
	_hp_label.modulate = UiStyle.blood if _hp_bar.is_low() else Color.WHITE
	_hp_max_label.text = "/ %d" % roundi(max_hp)
	_barrier_label.visible = barrier >= 1.0
	_barrier_label.text = "+%d" % roundi(barrier)
	_mana_bar.set_ratio(p.mana / maxf(p.stats["max_mana"], 1.0))
	_mana_label.text = str(floori(p.mana))
	_gold_label.text = tr("HUD_GOLD") % int(p.gold)
	_update_abilities(p, delta)
	_update_effects(p)
	_update_combat(p, barrier, delta)
	_update_sheet(p)
	if world.evacuation_view:
		_evacuation_bar.update(world.evacuation_view, world.view_player())
		_evacuation_bar.visible = _evacuation_bar.visible and not _sheet.visible
	spectator_panel.update(world)
	for c in _own:
		c.visible = p.alive
	var use_text := InteractHint.text(world, p)
	_hint.visible = use_text != "" and p.alive and not world.run_over
	if _hint.visible:
		_hint_label.text = use_text.to_upper()
	var fallen := Revival.nearest(world, p)
	_hint_bar.visible = fallen != null and fallen.revive_progress > 0.0
	if fallen:
		_hint_bar.set_ratio(fallen.revive_progress)
	var boss_prompt := world.boss_view.prompt(p) if world.boss_view and fallen == null else ""
	if boss_prompt != "":
		_hint.visible = true
		_hint_label.text = boss_prompt.to_upper()
	if world.paused and not world.loading_level:
		if world.resume_in > 0.0:
			_center.text = tr("HUD_RESUMING") % [ceili(world.resume_in), world.pause_by]
		else:
			var key := "HUD_PAUSED_DISCONNECT" if world.pause_disconnect else "HUD_PAUSED_BY"
			_center.text = "%s\n%s" % [tr(key) % world.pause_by,
				tr("HUD_PAUSE_HINT") % Binds.text(Binds.event_of("pause"))]
	elif _center.text != "":
		_center.text = ""
	_center.text = _center.text.to_upper()
	_center_band.visible = _center.text != ""


func _update_sheet(p: Player) -> void:
	# Not under the in-game menu or the end screen: there G and the wheel belong to what is on top.
	var sheet := Input.is_action_pressed("stat_sheet") and not menu_open and not console_open and not world.run_over
	if sheet and not _sheet.visible:
		_sheet.refresh(p)
	_sheet.visible = sheet
	var pointing := sheet or (Input.is_action_pressed("show_cursor") and not menu_open and not console_open
		and not world.run_over)
	_free_mouse(pointing, p)
	for c in _covered:
		c.visible = not sheet
	enemy_bars.visible = not sheet
	# It shows itself every frame, whoever hides it.
	_minimap.modulate.a = 0.0 if sheet else 1.0
	# Between the panels.
	_boss_bar.pivot_offset = Vector2(_boss_bar.size.x * 0.5, 0.0)
	_boss_bar.scale = Vector2.ONE * (BOSS_BAR_SHRUNK if sheet else 1.0)
	var under_boss: bool = _boss_bar.is_visible_in_tree() and not (_parts["boss_bar"] as HudPart).moved()
	_sheet.set_strip_top(_boss_bar.get_global_rect().end.y + 6.0 if under_boss else StatSheet.TOP)
	var at := _sheet.get_global_mouse_position()
	var tip := {}
	if sheet:
		_sheet.update(p)
		_sheet.set_run("%s   %s   %s" % [_gold_label.text, _timer_label.text, _difficulty_label.text])
		_sheet.hover(at)
	if pointing:
		tip = tip_at(at)
		if not tip.is_empty():
			Hooks.emit("sheet.tip", {"player": p, "tip": tip})
	_tip.point(tip, at)


## The cursor is there to point at things while the sheet is open or its own key is held. The menu and the end
## screen, which end both, keep it.
func _free_mouse(on: bool, p: Player) -> void:
	p.sheet_open = on
	if on and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_freed_mouse = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not on and _freed_mouse:
		_freed_mouse = false
		if not menu_open and not console_open and not world.run_over:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The tip of what is at this spot of the screen, on the open sheet or on the HUD; {} when there is none.
func tip_at(at: Vector2) -> Dictionary:
	if _sheet.visible and _sheet.covers(at):
		return _sheet.tip_at(at)
	for entry: Control in _tips:
		if entry.is_visible_in_tree() and entry.get_global_rect().has_point(at):
			return (_tips[entry] as Callable).call()
	return {}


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
	if _sheet.visible and world.local_player:
		_sheet.refresh(world.local_player)
	for c in _items_box.get_children():
		c.queue_free()
	_tips.clear()
	var p := world.local_player
	if p == null:
		return
	var shown := Content.visible_items(p.items)
	for item_id: String in shown:
		var def: ItemDef = Content.items[item_id]
		var icon := HudWidgets.ItemIcon.new(def, shown[item_id])
		_items_box.add_child(icon)
		_tips[icon] = HoverTip.of_item.bind(def, int(shown[item_id]))
	_refresh_abilities(p)
	if _sheet.visible:
		_sheet.refresh(p)


## The band at the bottom: the item's icon, name in its rarity colour, its short phrase and what it raised by how much.
func pickup(def: ItemDef) -> void:
	if Hooks.emit("hud.pickup", {"world": world, "hud": self, "item": def, "cancel": false}).get("cancel", false):
		return
	var p := world.local_player if world else null
	var stacks: int = p.items.get(def.id, 1) if p else 1
	var color := Content.rarity_color(def.rarity)
	for c in _pickup_icon.get_children():
		c.queue_free()
	var icon := HudWidgets.ItemIcon.new(def, 1)
	_pickup_icon.add_child(icon)
	_pickup_name.text = Describe.label(def.name_key, def.id).to_upper()
	_pickup_name.add_theme_color_override("font_color", color)
	_pickup_text.text = Describe.short(def, stacks)
	_pickup_text.visible = _pickup_text.text != ""
	_pickup.visible = true
	_pickup.modulate.a = 1.0
	if _pickup_tween:
		_pickup_tween.kill()
	_pickup_tween = _pickup.create_tween()
	_pickup_tween.tween_interval(3.0)
	_pickup_tween.tween_property(_pickup, "modulate:a", 0.0, 0.6)
	_pickup_tween.tween_callback(func() -> void: _pickup.visible = false)


## The bar in order: what is pressed, what works by itself, the special.
func _refresh_abilities(p: Player) -> void:
	for c in _abilities.get_children() + _movement.get_children():
		c.queue_free()
	_slots.clear()
	var levels := Abilities.owned(p.items)
	var specials: Array[Control] = []
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var slot: Control
		var level := int(levels.get(id, 1))
		if def.movement:
			slot = HudWidgets.MovementGauge.new(def, AbilityBinds.key_text(id), level)
			_movement.add_child(slot)
		else:
			slot = HudWidgets.AbilitySlot.new(def, AbilityBinds.key_text(id), level)
			if def.special:
				specials.append(slot)
			else:
				_abilities.add_child(slot)
		_slots[id] = slot
		_tips[slot] = func() -> Dictionary: return HoverTip.of_ability(def, p.items)
	_add_passives(p)
	for slot in specials:
		_abilities.add_child(slot)


func _add_passives(p: Player) -> void:
	var passives := Content.inborn_passives(p.items)
	_passives = GridContainer.new()
	_passives.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_passives.columns = clampi(ceili(passives.size() / 2.0), 1, HudWidgets.PassiveIcon.MAX_COLUMNS)
	_passives.add_theme_constant_override("h_separation", HudWidgets.PassiveIcon.GAP)
	_passives.add_theme_constant_override("v_separation", HudWidgets.PassiveIcon.GAP)
	_passives.visible = not passives.is_empty()
	_abilities.add_child(_passives)
	for item_id: String in passives:
		var def: ItemDef = Content.items[item_id]
		var level := int(passives[item_id])
		var icon := HudWidgets.PassiveIcon.new(def, level)
		_passives.add_child(icon)
		_tips[icon] = HoverTip.of_skill.bind(def, level)


func _update_abilities(p: Player, delta: float) -> void:
	var out := Abilities.weapon_out(p.ability_state)
	var winding := Abilities.winding(p.ability_state)
	var charge := 0.0
	for id: String in p.ability_state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.winding(p.ability_state[id]):
			charge = w.charge_of(float(p.ability_state[id][WeaponDef.GAUGE]))
	_charge.show_charge(charge, delta)
	for id: String in _slots:
		var s: Variant = p.ability_state.get(id)
		if s == null:
			continue
		if _slots[id] is HudWidgets.AbilitySlot:
			var def: AbilityDef = Content.abilities[id]
			_slots[id].update(s, p.mana, delta, def.armed and (out or winding and def.weapon == null))
		else:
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


## The other players: name and a health stroke; dim when dead.
func _update_team() -> void:
	for peer: int in world.players:
		var p: Player = world.players[peer]
		if p == world.local_player:
			continue
		if not _team.has(peer):
			var row := InkPanel.make(Vector4(26, 0, 30, 8), Vector2(0, 8), peer % 7, Vector4(40, 0, 0, 0))
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 0)
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(box)
			var name_label := HudStyle.caption(20)
			box.add_child(name_label)
			var bar := HudWidgets.ThinBar.new(UiStyle.hp, 7)
			bar.custom_minimum_size.x = 120
			bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			box.add_child(bar)
			var state := HudStyle.caption(14, UiStyle.dim)
			box.add_child(state)
			_team_box.add_child(row)
			_team[peer] = {"strip": row, "name": name_label, "bar": bar, "state": state}
		var t: Dictionary = _team[peer]
		var watched := world.spectator != null and world.spectator.target() == p
		(t.name as Label).text = ("▶ " if watched else "") + p.player_name.to_upper()
		(t.state as Label).text = TeammateInfo.status(p).to_upper()
		var share: float = p.hp / maxf(p.stats.get("max_health", 100.0), 1.0) if p.alive else 0.0
		(t.bar as HudWidgets.ThinBar).set_ratio(share)
		(t.bar as HudWidgets.ThinBar).set_color(UiStyle.blood if share < HudStyle.LOW_HP else UiStyle.hp)
		(t.strip as Control).modulate.a = 1.0 if p.alive else 0.45
	for peer: int in _team.keys():
		if not world.players.has(peer):
			(_team[peer].strip as Control).queue_free()
			_team.erase(peer)


func toast(text: String, color: Color = UiStyle.bone) -> void:
	var ctx := {"world": world, "hud": self, "text": text, "color": color, "cancel": false}
	Hooks.emit("hud.toast", ctx)
	if ctx.cancel:
		return
	var label := HudStyle.caption(24, ctx.color)
	label.text = str(ctx.text).to_upper()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toasts.add_child(label)
	var tw := label.create_tween().set_ignore_time_scale()  # news come in a pause too
	tw.tween_interval(2.5)
	tw.tween_property(label, "modulate:a", 0.0, 0.5)
	tw.tween_callback(label.queue_free)


func show_run_summary(summary: Dictionary) -> void:
	_center.text = ""
	_center_band.visible = false
	_pickup.visible = false
	run_screen.lobby_button.visible = world.lobby_available
	run_screen.show_summary(summary, world.local_player.player_name if world.local_player else "")
	if not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_restart_votes(ready_count: int, total: int, time_left: float) -> void:
	run_screen.set_votes(ready_count, total, time_left)


## The next run has started.
func hide_run_summary() -> void:
	if not run_screen.visible:
		return
	run_screen.visible = false
	if not menu_open and not console_open and not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
