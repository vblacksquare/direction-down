# gdlint: disable=max-file-lines
class_name Hud
extends CanvasLayer
## In-game HUD, built in code. All text goes through tr() keys.
##
## Layout after Risk of Rain 2, look of torn slabs of ink (Ink): currency and items top left, time and
## difficulty top right with the minimap under them, team on the left, health bottom left, abilities bottom right.
## In combat (a hit taken, a shot, an ability) the calm parts dim, so health and abilities stand out.

## Seconds after the last combat action that the HUD stays in combat mode.
const COMBAT_HOLD := 4.0
## Opacity of the calm parts (currency, items) in combat.
const COMBAT_DIM := 0.38
## The time and the difficulty stay readable in a fight: the run's pressure is in them.
const TIMER_DIM := 0.75
## A hit only points at the nearest enemy when it is this close (melee range and a margin).
const HIT_RANGE := 12.0
## Size of the boss's health between the panels of the open sheet.
const BOSS_BAR_SHRUNK := 0.62
## Between the slots of the ability bar, pixels.
const SLOT_GAP := 8
## The sides of an item in the strip, largest first: the strip takes the first that keeps it short.
const ITEM_SIDES: Array[float] = [36.0, 31.0, 27.0]
const ITEM_GAP := 3
## Rows of the item strip that are still a strip, not a wall.
const ITEM_ROWS := 4
## The item strip is no wider than this.
const ITEMS_WIDE := 340.0
## The vitals are this wide.
const VITALS_WIDTH := 286.0
## The newcomer's hint stays at the very bottom while its text can be this wide between the health and the abilities.
const HINT_NARROWEST := 360.0
## A canvas lower than this (a large interface on a small screen) has no room for everything at once.
const SMALL_CANVAS := 560.0
## A picked up card's words wrap past this, so that its band fits between the corners.
const PICKUP_TEXT := 300.0
## Toasts on screen at once: the older ones make way.
const TOASTS_MOST := 3
const TOASTS_WIDE := 600.0
## Metres within which the prices over things are looked at every frame; the others once in so many frames.
const PRICES_WITHIN := 40.0
const PRICE_TURNS := 16

var world: World
var _gold_label: Label
var _items_box: HFlowContainer
var _timer_label: Label
var _difficulty_label: Label
var _difficulty_bar: HudWidgets.ThreatBar
## How fast the difficulty grows, for the tip that says when the next stage comes.
var _threat := Threat.new()
var _journey_label: JourneyLabel
var _gold_exchange: GoldExchangeView
var _options_label: OptionsLabel
var _minimap: Minimap
var _boss_bar: BossBars
var _evacuation_bar: EvacuationBar
var _flight_bar: FlightBar
var _elite_tag: EliteTag
## Under all of the HUD.
var enemy_bars: EnemyBars
var _team_box: VBoxContainer
## peer id -> {box, name, bar}
var _team: Dictionary = {}
var _hp_label: Label
var _hp_max_label: Label
var _barrier_label: Label
var _effects: HudWidgets.EffectRow
var _hp_bar: HudWidgets.VitalBar
var _mana_bar: HudWidgets.ManaBar
var _mana_label: Label
var _danger: HudWidgets.DangerVignette
## Health plus barrier a frame ago, to feel a hit; the punch of the number after one, 1 down to 0.
var _life_shown := -1.0
var _punch := 0.0
var _abilities: HFlowContainer
var _charge: HudWidgets.ChargeArc
## Movement skills (the strafe), on the ability bar after the weapons.
var _movement: HBoxContainer
## ability id -> AbilitySlot
var _slots: Dictionary = {}
## Inborn skills that work by themselves, on the ability bar before the special.
var _passives: GridContainer
## What _refresh_abilities has put on the bar, to be made anew; the movement skills' box stays.
var _bar_entries: Array[Control] = []
## What of the HUD can be pointed at -> func() -> Dictionary, its tip (HoverTip).
var _tips: Dictionary = {}
var _toasts: VBoxContainer
## The choice of a new level, and how far the next one is.
var _level_cards: LevelCards
var _xp_bar: HudWidgets.ThinBar
var _xp_label: Label
var _xp_flare := 0.0
var _pickup: InkPanel
var _pickup_icon: Control
var _pickup_name: Label
var _pickup_rarity: Label
var _pickup_look: HudWidgets.PickupLook
var _pickup_text: Label
var _pickup_tween: Tween
var _hint: InkPanel
var _first_hints: FirstHints
var _captions: Captions
var _crosshair: Control
## What it stands on, with the marks round it: the crosshair itself may be a mod's, elsewhere.
var _aim: Control
var _crosshair_look: Array = []
var _price_turn := 0
var _hint_label: Label
## Under the hint: how far the teammate at the player's feet is revived.
var _hint_bar: HudWidgets.ThinBar
var _center: Label
var _center_band: InkPanel
var _hit: HudWidgets.HitIndicator
## The mark round the crosshair when the local player's hit lands.
var hit_marker: HitMarker
var _sheet: StatSheet
## The sheet's key opens it and closes it again; the key was down in the last frame.
var _sheet_on := false
var _sheet_key := false
var _pad := PadCursor.new()
var _pad_seen := 0
var _tip: HoverTip
## The open sheet or the held key of the cursor took the mouse from the game and gives it back afterwards.
var _freed_mouse := false
## Hidden while the sheet is open: its panels take their place and say the same.
var _covered: Array[Control] = []
## Why a player who is not alive only watches, and whom.
var spectator_panel: SpectatorPanel
## The parts that show the body of the player whose screen this is, hidden while there is none.
var _own: Array[Control] = []
## Whose health, purse, cards and abilities are shown: the local player, or the one they watch (seen_player), and what
## these were when they were last listed; a remote player's change without a call.
var _seen: Player
var _seen_kit: Array = []
## The player chosen on the sheet with its arrows (a peer id), 0: the sheet is of seen_player.
var _sheet_pick := 0
## Whose abilities are on the bar, the open sheet's player (shown_player), and what they were.
var _shown: Player
var _shown_kit: Array = []
## The end of the run, over everything else of the HUD.
var run_screen: RunSummaryScreen
## The end of a run is playing (RunEnding): the HUD is out of sight. The votes told meanwhile: [ready, total, seconds
## left, when].
var _ending := false
var _votes: Array = []
## The in-game menu is open (set by the entry point): the mouse stays free for it.
var menu_open := false
## A trader's panel is open: what is said about the trader need not be said under it.
var _trading := false
## Where the crosshair's holder stood before a mod's camera moved it (place_crosshair), null while it has not.
var _crosshair_home: Variant = null
## The console is open: the keys and the mouse are its.
var console_open := false
## CurrencyDef id -> its number beside the gold.
var _currency_labels: Dictionary = {}
## "" (gold) and CurrencyDef ids -> PurseCount.
var _purses: Dictionary = {}
var _objectives: ObjectivesView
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
	Relang.watch(self, _retext)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root = root
	_stash = Control.new()
	_stash.visible = false
	add_child(_stash)

	# Under all of the HUD: the screen itself says that the health is low.
	_danger = HudWidgets.DangerVignette.new()
	root.add_child(_danger)
	_danger.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	enemy_bars = EnemyBars.new()
	root.add_child(enemy_bars)
	enemy_bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# The group's marks, over the enemies' bars.
	var marks := PingView.new()
	marks.hud = self
	root.add_child(marks)
	var dock := EvacuationMarker.new()
	dock.hud = self
	root.add_child(dock)

	_hit = HudWidgets.HitIndicator.new()
	root.add_child(_hit)
	_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Top left: currency and the item strip.
	var gold := InkPanel.make(Vector4(28, 0, 44, 2), Vector2(0, 14), 1, Vector4(40, 0, 0, 0))
	gold.custom_minimum_size = Vector2(190, 0)
	_pin(gold, Control.PRESET_TOP_LEFT, Vector2(0, 16))
	root.add_child(gold)
	_gold_label = HudStyle.caption(30)
	var money := HBoxContainer.new()
	money.add_theme_constant_override("separation", 16)
	money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold.add_child(money)
	money.add_child(_gold_label)
	_purses[""] = PurseCount.new(_gold_label, UiStyle.bone, func(n: int) -> String: return tr("HUD_GOLD") % n)
	for id: String in Content.currencies:
		var def: CurrencyDef = Content.currencies[id]
		var label := HudStyle.caption(24)
		label.name = id.to_pascal_case()
		label.modulate = def.color
		money.add_child(label)
		_currency_labels[id] = label
		_purses[id] = PurseCount.new(label, def.color, func(n: int) -> String: return "%s %d" % [tr(def.name_key), n])
	# _arrange sizes it by what it holds.
	_items_box = HFlowContainer.new()
	_items_box.custom_minimum_size = Vector2(4 * ITEM_SIDES[0] + 3 * ITEM_GAP, 0)
	_items_box.add_theme_constant_override("h_separation", ITEM_GAP)
	_items_box.add_theme_constant_override("v_separation", ITEM_GAP)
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
	_difficulty_bar = HudWidgets.ThreatBar.new()
	danger.add_child(_difficulty_bar)
	_journey_label = JourneyLabel.new()
	danger.add_child(_journey_label)
	_options_label = OptionsLabel.new()
	danger.add_child(_options_label)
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
	# _arrange puts it at the middle of the left edge, or under the item strip when that reaches so far.
	_pin(_team_box, Control.PRESET_TOP_LEFT, Vector2(0, 220))
	root.add_child(_team_box)

	_covered.assign([gold, _items_box, timer_strip, _team_box])

	# Bottom left: effects, health, barrier, mana. No slab under them: they carry their own edge of ink.
	var vitals := VBoxContainer.new()
	# The lines of the display face are taller than its digits: the rows may overlap a little.
	vitals.add_theme_constant_override("separation", -2)
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.custom_minimum_size = Vector2(VITALS_WIDTH, 0)
	_pin(vitals, Control.PRESET_BOTTOM_LEFT, Vector2(26, -16), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	root.add_child(vitals)
	_effects = HudWidgets.EffectRow.new()
	vitals.add_child(_effects)
	_covered.append(_effects)
	var numbers := HBoxContainer.new()
	numbers.add_theme_constant_override("separation", 6)
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(numbers)
	_hp_label = _edged(56)
	numbers.add_child(_hp_label)
	_hp_max_label = _edged(21, Color(UiStyle.bone, 0.8))
	numbers.add_child(_hp_max_label)
	_barrier_label = _edged(21, UiStyle.barrier)
	numbers.add_child(_barrier_label)
	# On the base line of the big number.
	var face := HudStyle.display()
	for l: Label in [_hp_max_label, _barrier_label]:
		l.size_flags_vertical = Control.SIZE_SHRINK_END
		l.custom_minimum_size.y = face.get_height(21) + face.get_descent(56) - face.get_descent(21)
	_hp_bar = HudWidgets.VitalBar.new()
	vitals.add_child(_hp_bar)
	var mana_row := HBoxContainer.new()
	mana_row.add_theme_constant_override("separation", 10)
	mana_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(mana_row)
	_mana_bar = HudWidgets.ManaBar.new()
	_mana_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mana_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mana_row.add_child(_mana_bar)
	_mana_label = _edged(21, UiStyle.mana)
	mana_row.add_child(_mana_label)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 10)
	xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(xp_row)
	_xp_bar = HudWidgets.ThinBar.new(UiStyle.gold, 5)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(_xp_bar)
	_xp_label = _edged(17, UiStyle.gold)
	xp_row.add_child(_xp_label)

	# Bottom right: abilities, seven to a row, further rows above (a mod may add any number).
	_abilities = HFlowContainer.new()
	_abilities.custom_minimum_size = Vector2(7 * HudWidgets.AbilitySlot.SIZE + 6 * SLOT_GAP, 0)
	_abilities.alignment = FlowContainer.ALIGNMENT_END
	_abilities.reverse_fill = true
	_abilities.add_theme_constant_override("h_separation", SLOT_GAP)
	_abilities.add_theme_constant_override("v_separation", SLOT_GAP)
	_abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_abilities, Control.PRESET_BOTTOM_RIGHT, Vector2(-26, -10), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_abilities)

	# Among them the movement skills (the strafe): a box of their own, so a mod can take them elsewhere.
	_movement = HBoxContainer.new()
	_movement.add_theme_constant_override("separation", SLOT_GAP)
	_movement.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_abilities.add_child(_movement)

	# Over it: what a new level lets the hero choose from.
	_level_cards = LevelCards.new()
	_pin(_level_cards, Control.PRESET_BOTTOM_RIGHT, Vector2(-26, -96), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_level_cards)

	# Bottom centre, above: the item just picked up.
	_pickup = InkPanel.make(Vector4(24, 2, 30, 6), Vector2(14, 14), 4)
	_pin(_pickup, Control.PRESET_CENTER_BOTTOM, Vector2(0, -128), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_pickup)
	_pickup_look = HudWidgets.PickupLook.new()
	_pickup.add_child(_pickup_look)
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 12)
	pick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup.add_child(pick_row)
	_pickup_icon = Control.new()
	_pickup_icon.custom_minimum_size = Vector2.ONE * HudWidgets.PickupLook.ICON
	_pickup_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pickup_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(_pickup_icon)
	var pick_text := VBoxContainer.new()
	pick_text.add_theme_constant_override("separation", -3)
	pick_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(pick_text)
	_pickup_rarity = HudStyle.caption(14, UiStyle.dim)
	pick_text.add_child(_pickup_rarity)
	_pickup_name = HudStyle.caption(24)
	pick_text.add_child(_pickup_name)
	_pickup_text = HudStyle.label(15, 400, Color(UiStyle.bone, 0.85))
	pick_text.add_child(_pickup_text)
	_pickup.visible = false

	# Top centre: the boss's health.
	_boss_bar = BossBars.new()
	_pin(_boss_bar, Control.PRESET_CENTER_TOP, Vector2(0, 12), Control.GROW_DIRECTION_BOTH)
	root.add_child(_boss_bar)
	# In its place once the boss is dead: the way off the planet.
	_evacuation_bar = EvacuationBar.new()
	_pin(_evacuation_bar, Control.PRESET_CENTER_TOP, Vector2(0, 12), Control.GROW_DIRECTION_BOTH)
	root.add_child(_evacuation_bar)
	# In its place aboard the ship.
	_flight_bar = FlightBar.new()
	_pin(_flight_bar, Control.PRESET_CENTER_TOP, Vector2(0, 12), Control.GROW_DIRECTION_BOTH)
	root.add_child(_flight_bar)

	# No slab under the lines of these two: an edge of ink lets them be read over the sky.
	for bar: Control in [_evacuation_bar, _flight_bar]:
		for line: Label in bar.get_children():
			line.add_theme_color_override("font_outline_color", UiStyle.ink)
			line.add_theme_constant_override("outline_size", 8)

	# Top centre: other messages.
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_toasts, Control.PRESET_CENTER_TOP, Vector2(-300, 96))
	_toasts.custom_minimum_size = Vector2(TOASTS_WIDE, 0)
	root.add_child(_toasts)

	var crosshair := Control.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := Control.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.draw.connect(draw_crosshair.bind(lines))
	_crosshair = lines
	_aim = crosshair
	crosshair.add_child(lines)
	_charge = HudWidgets.ChargeArc.new()
	crosshair.add_child(_charge)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	root.add_child(crosshair)
	hit_marker = HitMarker.new()
	crosshair.add_child(hit_marker)

	_elite_tag = EliteTag.new()
	root.add_child(_elite_tag)

	_objectives = ObjectivesView.new()
	root.add_child(_objectives)
	_objectives.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pin(_objectives.rows, Control.PRESET_CENTER_RIGHT, Vector2(-28, 0), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH)
	root.add_child(_objectives.rows)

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

	# Big messages (death, the end of a pause): a slab of ink across the middle.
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
	_own.assign([vitals, _abilities])

	_first_hints = FirstHints.new()
	_pin(_first_hints, Control.PRESET_CENTER_BOTTOM, Vector2(0, -24), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_first_hints)

	_captions = Captions.new()
	_pin(_captions, Control.PRESET_CENTER_BOTTOM, Vector2(0, -132), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(_captions)

	_sheet = StatSheet.new()
	_sheet.difficulty_tip = threat_tip
	_sheet.drop_requested.connect(func(item_id: String) -> void: world.request_drop(item_id))
	_sheet.cycle_requested.connect(cycle_sheet)
	root.add_child(_sheet)
	_tip = HoverTip.new()
	root.add_child(_tip)

	run_screen = RunSummaryScreen.new()
	root.add_child(run_screen)
	run_screen.restart_pressed.connect(func() -> void: world.request_restart())
	run_screen.lobby_pressed.connect(func() -> void: world.request_lobby())
	run_screen.menu_pressed.connect(func() -> void: world.leave_requested.emit())

	_part("danger_vignette", _danger)
	_part("enemy_bars", enemy_bars)
	_part("pings", marks)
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
	_part("effects", _effects, "vitals")
	_part("health_bar", _hp_bar, "vitals")
	_part("mana", mana_row, "vitals")
	_part("experience", xp_row, "vitals")
	_part("abilities", _abilities)
	_part("movement", _movement, "abilities")
	_part("level_cards", _level_cards)
	_part("pickup", _pickup)
	_part("boss_bar", _boss_bar)
	_part("first_hints", _first_hints)
	_gold_exchange = GoldExchangeView.new()
	_pin(_gold_exchange, Control.PRESET_CENTER_BOTTOM, Vector2(0, -190), Control.GROW_DIRECTION_BOTH)
	_root.add_child(_gold_exchange)
	_part("gold_exchange", _gold_exchange)
	_part("captions", _captions)
	_part("evacuation_bar", _evacuation_bar)
	_part("flight_bar", _flight_bar)
	_part("toasts", _toasts)
	_part("crosshair", lines, "", crosshair)
	_part("charge", _charge, "", crosshair)
	_part("hit_marker", hit_marker, "", crosshair)
	_part("elite_tag", _elite_tag)
	_part("hint", _hint)
	_part("center", _center_band)
	_part("spectator", spectator_panel)
	_part("objectives", _objectives.rows)
	_part("objective_marks", _objectives)


## `block`: the part it sits in, "" for none; `outer`: the same as a control that is no part.
func _part(part_name: String, control: Control, block: String = "", outer: Control = null) -> void:
	control.name = part_name.to_pascal_case()
	if block != "":
		outer = (_parts[block] as HudPart).control
	_parts[part_name] = HudPart.new(control, _root, _stash, _sheet, outer)
	if block != "":
		(_parts[block] as HudPart).nested.append(_parts[part_name])


## The four strokes round the middle, as large, coloured and edged as the settings have them.
static func draw_crosshair(on: Control) -> void:
	var k: float = Settings.values.crosshair_size
	var edge: float = Settings.values.crosshair_outline
	var color := Access.crosshair_color(UiStyle.bone)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		if edge > 0.0:
			var over := maxf(edge - 1.0, 0.0)
			on.draw_line(d * (6.0 * k - over), d * (13.0 * k + over), Color(0, 0, 0, 0.5 if edge <= 1.0 else 0.85),
				2.0 * k + 2.0 * edge)
		on.draw_line(d * 6.0 * k, d * 13.0 * k, color, 2.0 * k)


## Room for what has grown (large interface or texts): the minimap and the item strip go below the blocks over
## them, a long strip takes more to a row and then shrinks, and the newcomer's hint goes above the corner blocks
## when there is no room between them. A part a mod has placed stays where it was put.
func _arrange() -> void:
	var timer: Control = (_parts["timer"] as HudPart).control
	var gold: Control = (_parts["gold"] as HudPart).control
	var vitals: Control = (_parts["vitals"] as HudPart).control
	var canvas := _root.size
	_fit_abilities()
	if not (_parts["vitals"] as HudPart).moved():
		# Narrower when the ability bar leaves less: large interface on a small screen.
		var free := _abilities.position.x - vitals.position.x - 12.0
		var wide := floorf(clampf(free, 180.0, VITALS_WIDTH))
		if vitals.custom_minimum_size.x != wide:
			vitals.custom_minimum_size.x = wide
	if not (_parts["minimap"] as HudPart).moved():
		_drop_to(_minimap, maxf(92.0, timer.position.y + timer.size.y + 4.0))
	if not (_parts["first_hints"] as HudPart).moved():
		# Between the corner blocks if there is room, else above them and narrow enough to pass the minimap.
		var gap := _bottom_gap(vitals)
		var room := gap.y - gap.x - 44.0
		var narrow := room < HINT_NARROWEST
		var between := canvas.x - 2.0 * (canvas.x - _minimap.position.x) - 60.0
		if _level_cards.visible:
			between = minf(between, _clear_of_cards().y - _clear_of_cards().x)
		_first_hints.set_width(clampf(between, 260.0, FirstHints.WIDTH) if narrow else minf(room, FirstHints.WIDTH))
		_lift(_first_hints, -(maxf(vitals.size.y, _abilities.size.y) + 30.0) if narrow else -16.0)
		_slide(_first_hints, _into(_clear_of_cards() if narrow else gap, _first_hints.size.x))
	var strip_bottom := 0.0
	if not (_parts["items"] as HudPart).moved():
		var top := maxf(66.0, gold.position.y + gold.size.y + 2.0)
		_drop_to(_items_box, top)
		strip_bottom = _arrange_items(top, vitals)
	if not (_parts["team"] as HudPart).moved():
		# At the middle of the left edge; under the strip if that comes down so far, clear of the vitals.
		var high := _team_box.get_combined_minimum_size().y
		var at := maxf(canvas.y * 0.5 - 104.0, strip_bottom + 10.0)
		_drop_to(_team_box, floorf(maxf(minf(at, vitals.position.y - high - 6.0), 66.0)))
	_arrange_top()
	_arrange_level()
	_arrange_bottom(vitals)
	_arrange_spectator(vitals)


## The item strip: large icons while there are few, smaller and wider as they come, short of the boss's health
## above and of the team and the vitals below. Returns where it ends.
func _arrange_items(top: float, vitals: Control) -> float:
	var canvas := _root.size
	var icons: Array[Node] = _items_box.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	var floor_y := vitals.position.y - 8.0
	if _first_hints.visible:
		floor_y = minf(floor_y, _first_hints.position.y - 6.0)
	if _team_box.visible and _team_box.get_child_count() > 0 and not (_parts["team"] as HudPart).moved():
		floor_y -= _team_box.get_combined_minimum_size().y + 10.0
	var room := maxf(floor_y - top, ITEM_SIDES[0])
	# Short of the boss's health at the top, and never a third of the screen.
	var beside := canvas.x * 0.5 - _boss_bar.get_combined_minimum_size().x * 0.5 - _items_box.position.x - 8.0
	var limit := beside if _boss_bar.visible else minf(ITEMS_WIDE, canvas.x * 0.3)
	var side := ITEM_SIDES[0]
	var across := 4
	var rows := 0
	for s: float in ITEM_SIDES:
		side = s
		var cell := s + ITEM_GAP
		across = clampi(floori((limit + ITEM_GAP) / cell), 4, 12)
		rows = ceili(icons.size() / float(across))
		if rows <= ITEM_ROWS and rows * cell <= room:
			break
	for icon: Node in icons:
		(icon as HudWidgets.ItemIcon).set_side(side)
	var wide := across * (side + ITEM_GAP) - ITEM_GAP
	if _items_box.custom_minimum_size.x != wide:
		_items_box.custom_minimum_size.x = wide
	# What still does not fit is drawn smaller.
	var high := maxf(rows * (side + ITEM_GAP) - ITEM_GAP, 0.0)
	_items_box.scale = Vector2.ONE * minf(1.0, room / maxf(high, 1.0))
	return top + high * _items_box.scale.y


## Under the bars at the top centre: the messages. The way off and the flight keep to the room between the corners,
## as the boss's health does, and take a second line rather than run under the clock.
func _arrange_top() -> void:
	var timer: Control = (_parts["timer"] as HudPart).control
	var corner := _root.size.x - minf(_minimap.position.x, timer.position.x)
	var room := clampf(_root.size.x - 2.0 * corner - 16.0, 200.0, EvacuationBar.WIDTH)
	for bar: Control in [_evacuation_bar, _flight_bar]:
		if bar.visible and bar.custom_minimum_size.x != room:
			bar.custom_minimum_size.x = room
			bar.offset_left = 0.0
			bar.offset_right = 0.0
		if bar.visible:
			bar.offset_bottom = bar.offset_top  # as tall as its lines, however many they are now
	var below := 96.0
	for c: Control in [_boss_bar, _evacuation_bar, _flight_bar]:
		if c.visible:
			below = maxf(below, c.position.y + c.size.y * c.scale.y + 6.0)
	# The words of a planet's tide are in this column too.
	var sea := world.level.get_node_or_null("Tide") as TideView if world and world.level else null
	if sea:
		below = sea.under(below)
	if not (_parts["toasts"] as HudPart).moved():
		_drop_to(_toasts, below)
		# Between the team and the minimap, not under them.
		var wide := clampf(_root.size.x - 2.0 * (Minimap.SIDE + 40.0), 300.0, TOASTS_WIDE)
		_toasts.custom_minimum_size.x = wide
		_toasts.offset_left = -wide * 0.5
		_toasts.offset_right = wide * 0.5


## The choice of a new level stands on the ability bar; the objectives, in the middle of the same edge, make way.
func _arrange_level() -> void:
	if not (_parts["level_cards"] as HudPart).moved():
		_lift(_level_cards, -(_abilities.size.y + 22.0))
	if not (_parts["objectives"] as HudPart).moved():
		var rows := _objectives.rows
		var up := 0.0
		if _level_cards.visible and rows.get_child_count() > 0:
			up = minf(_level_cards.position.y - 10.0 - (_root.size.y + rows.size.y) * 0.5, 0.0)
		if rows.offset_top + rows.offset_bottom != up * 2.0:
			var high := rows.offset_bottom - rows.offset_top
			rows.offset_top = up - high * 0.5
			rows.offset_bottom = up + high * 0.5


## Who is watched, between their health and their abilities, or over both when it does not fit there.
func _arrange_spectator(vitals: Control) -> void:
	if not spectator_panel.visible or (_parts["spectator"] as HudPart).moved():
		return
	var gap := _bottom_gap(vitals)
	var wide := spectator_panel.get_combined_minimum_size().x
	var fits := not vitals.visible or wide <= gap.y - gap.x
	_lift(spectator_panel, -24.0 if fits else -(maxf(vitals.size.y, _abilities.size.y) + 24.0))
	_slide(spectator_panel, _into(gap, wide) if fits and vitals.visible else 0.0)


## Over the bottom middle, from below: the newcomer's hint, the picked up card, the captions of sounds.
func _arrange_bottom(vitals: Control) -> void:
	var canvas := _root.size
	var pick_top := 0.0
	# A small screen has no room for both what to press now and a lesson: the lesson steps aside.
	var lesson := _first_hints.visible and not (canvas.y < SMALL_CANVAS and _hint.visible)
	_first_hints.modulate.a = 1.0 if lesson or not _first_hints.visible else 0.0
	if not (_parts["pickup"] as HudPart).moved():
		# A small canvas has no room for the whole band: only the name and the rarity, over the abilities.
		var cramped := canvas.y < SMALL_CANVAS
		var telling := not cramped and _pickup_text.text != ""
		if _pickup_text.visible != telling:
			_pickup_text.visible = telling
			_pickup.reset_size()
		var gap := _bottom_gap(vitals)
		var wide := _pickup.get_combined_minimum_size().x
		if cramped:
			# Beside the health, under the crosshair.
			var low := -(_abilities.size.y + 18.0)
			if lesson:
				low = minf(low, _first_hints.position.y - canvas.y - 4.0)
			var beside := roundf(gap.x + wide * 0.5 - canvas.x * 0.5)
			if _level_cards.visible and gap.x + wide > _clear_of_cards().y:
				low = minf(low, -(vitals.size.y + 24.0))
				beside = _into(_clear_of_cards(), wide)
			_lift(_pickup, low)
			_slide(_pickup, beside)
		else:
			# Out of the fight: between the corners if it fits, else over them. Beside the cards of a level either way.
			gap.y = minf(gap.y, _clear_of_cards().y)
			var fits := wide <= gap.y - gap.x
			var low := -20.0 if fits else -(maxf(vitals.size.y, _abilities.size.y) + 16.0)
			if lesson:
				low = minf(low, _first_hints.position.y - canvas.y - 16.0)
			_lift(_pickup, low)
			_slide(_pickup, _into(gap if fits else _clear_of_cards(), wide))
		if _pickup.visible:
			pick_top = _pickup.position.y - canvas.y - 8.0
	if not (_parts["captions"] as HudPart).moved():
		_captions.most = 2 if canvas.y < SMALL_CANVAS else Captions.MOST  # four would pile into the notices
		# Over the picked up card's band; on a small canvas over the hint, clear of the crosshair.
		var low := -132.0  # under the hero's feet, not across their body
		if canvas.y < SMALL_CANVAS:
			# The key prompt stands under the crosshair: with one up the captions lie low, clear of it.
			low = -(maxf(vitals.size.y, _abilities.size.y) + (4.0 if _hint.visible else 30.0))
			if lesson:
				low = _first_hints.position.y - canvas.y - 4.0
		_lift(_captions, minf(low, pick_top))
		_slide(_captions, _into(_clear_of_cards(), _captions.size.x))


## The bar is as wide as what is on it, up to seven slots, where it wraps: what is left of the bottom is free.
func _fit_abilities() -> void:
	var content := -float(SLOT_GAP)
	for c: Node in _abilities.get_children():
		if (c as Control).visible and not c.is_queued_for_deletion():
			content += (c as Control).get_combined_minimum_size().x + SLOT_GAP
	var most := 7.0 * HudWidgets.AbilitySlot.SIZE + 6.0 * SLOT_GAP
	var wide := clampf(content, HudWidgets.AbilitySlot.SIZE, most)
	if _abilities.custom_minimum_size.x != wide:
		_abilities.custom_minimum_size.x = wide


## The room at the bottom between the health and the abilities: x from, y to.
func _bottom_gap(vitals: Control) -> Vector2:
	return Vector2(vitals.position.x + vitals.size.x + 8.0, _abilities.position.x - 8.0)


## The room over the bottom corners: x from, y to. All of it but where the cards of a new level stand.
func _clear_of_cards() -> Vector2:
	return Vector2(8.0, _level_cards.left() - 8.0 if _level_cards.visible else _root.size.x - 8.0)


## How far off the middle a thing `wide` must stand to be in the gap: no further than it has to.
func _into(gap: Vector2, wide: float) -> float:
	var middle := _root.size.x * 0.5
	return roundf(clampf(middle, gap.x + wide * 0.5, maxf(gap.y - wide * 0.5, gap.x + wide * 0.5)) - middle)


func _slide(c: Control, by: float) -> void:
	if c.offset_left != by:
		c.offset_left = by
		c.offset_right = by


## Moves a control that grows upwards so that it ends `low` over the bottom edge (negative).
func _lift(c: Control, low: float) -> void:
	if c.offset_bottom != low:
		c.offset_top = low
		c.offset_bottom = low


func _drop_to(c: Control, top: float) -> void:
	if c.offset_top != top:
		c.offset_bottom += top - c.offset_top
		c.offset_top = top


## Whether the character sheet is open (a newcomer's hint about it is done with then).
func sheet_shown() -> bool:
	return _sheet.visible


## A part of the HUD by its name (part_names(), docs/modding.md), to hide, move, restyle or replace; null for a name
## there is no part of.
func part(part_name: String) -> HudPart:
	if not _parts.has(part_name):
		Mods.report("hud: no part \"%s\"%s" % [part_name, ModCheck.hint(part_name, _parts.keys())])
	return _parts.get(part_name)


## Adds a control of a mod's as a part of the HUD: after the part `after`, in the same box, or else over the screen,
## where HudPart.place puts it. Its part is found by `part_name` like the game's.
func add(part_name: String, control: Control, after: String = "") -> HudPart:
	if _parts.has(part_name):
		Mods.report("hud: there is a part \"%s\" already" % part_name)
		return _parts[part_name]
	if after != "" and not _parts.has(after):
		part(after)  # says so
	var next: HudPart = _parts.get(after)
	if control.get_parent():
		control.get_parent().remove_child(control)
	if next:
		var beside: Control = next.holder()
		beside.get_parent().add_child(control)
		beside.get_parent().move_child(control, beside.get_index() + 1)
	else:
		_root.add_child(control)
		_root.move_child(control, _sheet.get_index())
	control.name = part_name.to_pascal_case()
	_parts[part_name] = HudPart.new(control, _root, _stash, _sheet)
	return _parts[part_name]


func part_names() -> PackedStringArray:
	return PackedStringArray(_parts.keys())


func _process(delta: float) -> void:
	if world == null or _ending:
		return
	_update(delta)
	for p: HudPart in _parts.values():
		p.sync()


## The prices over the objects of the map: a hundred and more of them, so those too far to be read take turns.
func _update_prices() -> void:
	var eye := get_viewport().get_camera_3d()
	# A spectator reads the prices of the one they watch.
	var buyer := seen_player() if world.local_player else null
	_price_turn += 1
	var turn := _price_turn
	for o: Dictionary in world.objects.list.values():
		var node: Node3D = o.get("node")
		if node == null:
			continue
		turn += 1
		if eye and turn % PRICE_TURNS != 0 \
				and node.global_position.distance_squared_to(eye.global_position) > PRICES_WITHIN * PRICES_WITHIN:
			continue
		var asked := world.objects.price_of(buyer, o)
		MapObjectView.update_cost(node, asked.price, Content.currencies.get(asked.currency))
		if eye:
			MapObjectView.face_prices(node, eye.global_position)


func show_gold_exchange(gold: int, xp: int) -> void:
	_gold_exchange.show_exchange(gold, xp)


func _update(delta: float) -> void:
	_minimap.world = world
	_captions.world = world
	var look := [Settings.values.crosshair_size, Settings.values.crosshair_color, Settings.values.crosshair_outline]
	if look != _crosshair_look:
		_crosshair_look = look
		_crosshair.queue_redraw()
	_arrange()
	var t := int(world.run_time)
	_timer_label.text = "%02d:%02d" % [t / 60, t % 60]
	var stands := world.paused and not world.loading_level
	_update_threat(stands)
	_objectives.world = world
	_objectives.update()
	_journey_label.update(world)
	_gold_exchange.update(world.loading_level, delta)
	_options_label.update(world)
	_update_prices()
	_update_team()
	enemy_bars.update(world, delta)
	_elite_tag.update(world, enemy_bars)
	if world.boss_view:
		_update_boss_bars()
	var me := world.local_player
	if me == null:
		return
	var p := seen_player()
	_follow_seen(p)
	var max_hp: float = p.stats["max_health"]
	var barrier: float = p.barrier[0] + p.barrier[1] + p.barrier[2]
	_hp_bar.set_values(p.hp, max_hp, barrier, delta)
	_feel_hits(p, max_hp, barrier, delta)
	_hp_label.text = str(ceili(p.hp))
	_hp_label.modulate = UiStyle.blood if _hp_bar.is_low() else Color.WHITE
	_hp_max_label.text = "/ %d" % roundi(max_hp)
	_barrier_label.visible = barrier >= 1.0
	_barrier_label.text = "+%d" % roundi(barrier)
	_mana_bar.set_values(p.mana, p.stats["max_mana"], delta)
	_mana_label.text = str(floori(p.mana))
	_update_level(p, delta)
	(_purses[""] as PurseCount).update(int(p.gold), delta)
	for id: String in _currency_labels:
		var amount := int(world.currencies.of(p, id))
		(_purses[id] as PurseCount).update(amount, delta, amount > 0 or (Content.currencies[id] as CurrencyDef).always)
	_effects.update(p.effects)
	_update_combat(p, barrier, delta)
	_update_sheet(p)
	_update_abilities(p, delta)
	if world.evacuation_view:
		_evacuation_bar.update(world.evacuation_view, world.view_player())
		_evacuation_bar.visible = _evacuation_bar.visible and not _sheet.visible
	if world.flight_view:
		_flight_bar.update(world.flight_view, world.view_player())
		_flight_bar.visible = _flight_bar.visible and not _sheet.visible
	spectator_panel.update(world)
	_first_hints.update(world, me, _sheet.visible or menu_open or world.run_over, delta)
	if menu_open:
		_pickup.visible = false
	_update_under_title()
	for c in _own:
		c.visible = p.alive
	_aim.visible = me.alive
	var use_text := InteractHint.text(world, me)
	_hint.visible = use_text != "" and me.alive and not world.run_over and not _trading
	if _hint.visible:
		_hint_label.text = use_text.to_upper()
	var fallen := Revival.nearest(world, me)
	var taking := world.evacuation_view.hold_ratio if world.evacuation_view and fallen == null else 0.0
	_hint_bar.visible = (fallen != null and fallen.revive_progress > 0.0) or taking > 0.0
	if fallen:
		_hint_bar.set_ratio(fallen.revive_progress)
	elif taking > 0.0:
		_hint_bar.set_ratio(taking)
	var boss_prompt := world.boss_view.prompt(me) if world.boss_view and fallen == null else ""
	if boss_prompt != "":
		_hint.visible = true
		_hint_label.text = boss_prompt.to_upper()
	if me.zone_aim and me.zone_aim.active():
		_hint.visible = true
		_hint_label.text = (tr("HUD_ZONE_HINT") % [Binds.hint(ZoneAim.CONFIRM),
			Binds.hint(ZoneAim.CANCEL)]).to_upper()
	# A pause itself is told by the timer and the in-game menu, not across the middle; only its end is counted there.
	if world.paused and not world.loading_level and world.resume_in > 0.0:
		_center.text = tr("HUD_RESUMING") % [ceili(world.resume_in), world.pause_by]
	elif world.paused and world.pause_holds.reason_text() != "" and world.scenes.player == null:
		_center.text = world.pause_holds.reason_text()
	elif _center.text != "":
		_center.text = ""
	_center.text = _center.text.to_upper()
	_center_band.visible = _center.text != ""
	if Hooks.has_handlers("hud.update"):
		_emit_update(me)


## Whose screen this is: the local player's, or that of the one they watch while not alive, unless it is another
## team's, whose health is not told.
func seen_player() -> Player:
	var p := world.view_player() if world else null
	return p if p == null or p.is_local or TeammateInfo.health_shown(p) else world.local_player


## Whose sheet is up while it is open: the one chosen with the arrows, else seen_player(). Also a player who may be
## chosen no more (gone, or of another team now) gives way to that one.
func sheet_player() -> Player:
	var picked: Player = world.players.get(_sheet_pick) if _sheet_pick != 0 else null
	if picked == null or not TeammateInfo.health_shown(picked):
		_sheet_pick = 0
		return seen_player()
	return picked


## Whose cards and abilities the sheet and the ability bar are about: the health and the purse stay seen_player's.
func shown_player() -> Player:
	return sheet_player() if _sheet.visible else seen_player()


## The peer ids of the players whose sheet may be looked at, in order.
func sheet_players() -> Array:
	var ids: Array = world.players.keys().filter(
		func(id: int) -> bool: return TeammateInfo.health_shown(world.players[id]))
	ids.sort()
	return ids


## The open sheet of the next player (step 1) or the one before (-1).
func cycle_sheet(step: int) -> void:
	var ids := sheet_players()
	if not _sheet.visible or ids.size() < 2:
		return
	var next: int = ids[posmod(ids.find(sheet_player().peer_id) + step, ids.size())]
	# Back at one's own place: the sheet goes with seen_player again.
	_sheet_pick = 0 if next == seen_player().peer_id else next
	_follow_shown()
	_update_switcher()


func _update_switcher() -> void:
	var p := sheet_player()
	var ids := sheet_players()
	_sheet.set_switcher(p, ids.find(p.peer_id), ids.size())


## What a remote player's list and bar are made of; it changes without a call. The local player's own says so.
static func _kit(p: Player) -> Array:
	return [] if p.is_local else [p.items.hash(), p.ability_state.keys().hash(), p.character]


## Lists anew when the sheet or the bar is about somebody else now, or about something else of theirs.
func _follow_shown() -> void:
	var p := shown_player()
	if p != _shown or _kit(p) != _shown_kit:
		refresh_items()


## Another's screen instead of the one before: nothing that differs between the two has just happened to anybody.
func _follow_seen(p: Player) -> void:
	var kit := _kit(p)
	if p == _seen and kit == _seen_kit:
		return
	if p != _seen:
		_life_shown = -1.0
		_last_life = -1.0
		_last_charges.clear()
		_hp_bar.forget()
		for purse: PurseCount in _purses.values():
			purse.forget()
	var first := _seen == null
	_seen = p
	_seen_kit = kit
	if not first or not p.is_local:
		refresh_items()


func _update_level(p: Player, delta: float) -> void:
	_xp_bar.set_ratio(p.xp / Experience.needed(p.hero_level))
	_xp_flare = maxf(_xp_flare - delta, 0.0)
	_xp_bar.set_color(UiStyle.gold.lerp(UiStyle.bone, minf(_xp_flare, 1.0)))
	_xp_label.text = tr("HUD_LEVEL") % p.hero_level
	_level_cards.world = world
	_level_cards.update(world.local_player, _sheet.visible or menu_open or world.run_over, _root.size.y < SMALL_CANVAS, delta)


## The hero has reached this level: the bar flares up. What there is to choose comes with the offer.
func level_up(_level: int) -> void:
	_xp_flare = 1.5


## A hit jolts the health's number; one that took a real piece of it, and a low health, show on the screen's edge.
func _feel_hits(p: Player, max_hp: float, barrier: float, delta: float) -> void:
	var life := p.hp + barrier
	if p.alive and _life_shown >= 0.0 and life < _life_shown - 0.5:
		_punch = 1.0
		if _life_shown - life > max_hp * 0.04:
			_danger.strike()
	_life_shown = life
	_punch = maxf(_punch - delta * 5.0, 0.0)
	_hp_label.pivot_offset = Vector2(0.0, _hp_label.size.y * 0.75)
	_hp_label.scale = Vector2.ONE * (1.0 + (0.18 * _punch * _punch if Settings.values.menu_motion else 0.0))
	_danger.show_health(p.hp / maxf(max_hp, 1.0), p.alive and not world.run_over, delta)


## The name of the stage of threat at the top right, in its colour, and the stroke towards the next one.
func _update_threat(stands: bool) -> void:
	var list := Threat.stages()
	var i := Threat.stage_at(world.difficulty)
	var stage: ThreatDef = list[i] if i >= 0 else null
	var words := tr(stage.name_key) if stage else tr("HUD_DIFFICULTY") % world.difficulty
	_difficulty_label.text = (tr("HUD_PAUSED") if stands else words).to_upper()
	var color: Color = stage.color if stage and not stands else UiStyle.dim
	if _difficulty_label.get_theme_color("font_color") != color:
		_difficulty_label.add_theme_color_override("font_color", color)
	_difficulty_bar.set_difficulty(world.difficulty)
	var info := world.level_info()
	_threat.observe(world.run_time, world.difficulty,
		Threat.rule_rate(world.run_player_count(), int(info.get("stage", 0))))


## What the tip over the difficulty says (Threat.tip).
func threat_tip() -> Dictionary:
	var info := world.level_info()
	var stage := int(info.get("stage", 0))
	var players := world.run_player_count()
	return Threat.tip({"difficulty": world.difficulty, "players": players, "alive": world.alive_player_count(),
		"journey_stage": stage, "planet": PlanetDef.current.id if PlanetDef.current else "",
		"raised": world.alarm_view.raised() if world.alarm_view else [],
		"rate": _threat.rate(Threat.rule_rate(players, stage)), "options": info.get("options", {})})


## Everything the HUD shows of the player as plain data, for a mod that draws its own.
func _emit_update(p: Player) -> void:
	var abilities: Array = []
	var table := p.ability_state.keys()
	table.sort_custom(func(a: String, b: String) -> bool: return Abilities.index_of(a) < Abilities.index_of(b))
	for id: String in table:
		var def: AbilityDef = Content.abilities[id]
		var s: Array = p.ability_state[id]
		abilities.append({"id": id, "name": tr(def.name_key), "key": AbilityBinds.tag_text(id), "charges": int(s[0]),
			"max_charges": int(s[2]), "recharge": float(s[1]), "cooldown": Abilities.cooldown_of(def, p.stats, p.level_of(id, "cooldown")),
			"mana_cost": Abilities.cost_of(def, p.stats, p.level_of(id, "mana_cost"))})
	var effects: Array = []
	for e: int in p.effects:
		effects.append({"id": Effects.defs()[e].id, "time": float(p.effects[e][0]), "stacks": int(p.effects[e][1])})
	var bosses: Array = []
	var boss := {}
	var nearest := INF
	for fight: Dictionary in world.boss_view.all_states() if world.boss_view else []:
		if fight.stage != "fight":
			continue
		var entry := {"fight": int(fight.get("id", 0)), "def_id": fight.def_id, "hp": fight.hp, "max_hp": fight.max_hp,
			"phase": fight.phase, "phases": fight.phases, "group": fight.get("group", ""), "mini": fight.get("mini", false),
			"name_key": fight.get("name_key", "")}
		bosses.append(entry)
		# The main fight's, else the nearest boss's; a mini-boss is not "the boss".
		var at: Variant = world.boss_view.spot(fight)
		var away := -1.0 if entry.fight == 0 else (p.position.distance_to(at) if at != null else 1.0e9)
		if not entry.mini and away < nearest:
			nearest = away
			boss = entry
	var money := {}
	for id: String in Content.currencies:
		money[id] = world.currencies.of(p, id)
	Hooks.emit("hud.update", {"world": world, "player": p, "vitals": {"hp": p.hp, "max_hp": p.stats["max_health"],
		"barrier": p.barrier[0] + p.barrier[1] + p.barrier[2], "mana": p.mana, "max_mana": p.stats["max_mana"],
		"gold": p.gold, "currencies": money, "alive": p.alive}, "abilities": abilities, "items": p.items,
		"effects": effects, "boss": boss, "bosses": bosses, "hint": _hint_label.text if _hint.visible else "", "center": _center.text,
		"run_time": world.run_time, "difficulty": world.difficulty, "threat": _threat_id()})


func _update_boss_bars() -> void:
	var viewer := world.view_player()
	# As wide as there is room for between the corners, and under the way off the planet when both are told.
	if not (_parts["boss_bar"] as HudPart).moved():
		var timer: Control = (_parts["timer"] as HudPart).control
		var side := _root.size.x - minf(_minimap.position.x, timer.position.x)
		_boss_bar.set_width(clampf(_root.size.x - 2.0 * side - 24.0, 260.0, BossBar.WIDTH))
		_drop_to(_boss_bar, 12.0 + (_evacuation_bar.size.y + 4.0 if _evacuation_bar.visible else 0.0))
	_boss_bar.update(world.boss_view, viewer.position if viewer else Vector3.ZERO, world.enemy_view)


func _threat_id() -> String:
	var i := Threat.stage_at(world.difficulty)
	return (Threat.stages()[i] as ThreatDef).id if i >= 0 else ""


func _update_sheet(p: Player) -> void:
	# Not under the in-game menu or the end screen: there G and the wheel belong to what is on top.
	# A press that ends within the frame counts too.
	var key := Gamepad.pressed("stat_sheet") or Gamepad.just_pressed("stat_sheet")
	# Key tags name the buttons of the device used last.
	if _pad_seen != Gamepad.revision:
		_pad_seen = Gamepad.revision
		refresh_items()
	if not Settings.values.toggle_sheet:
		_sheet_on = key
	elif key and not _sheet_key:
		_sheet_on = not _sheet_on
	_sheet_key = key
	if menu_open or console_open or world.run_over:
		_sheet_on = false
	var sheet := _sheet_on
	var opened := sheet and not _sheet.visible
	_sheet.visible = sheet
	if not sheet:
		_sheet_pick = 0
	_follow_shown()
	var shown := shown_player()
	if opened:
		_sheet.refresh(shown)
	var pointing := sheet or (Input.is_action_pressed("show_cursor") and not menu_open and not console_open
		and not world.run_over)
	_free_mouse(pointing, world.local_player)
	for c in _covered:
		c.visible = not sheet
	enemy_bars.visible = not sheet
	# It shows itself every frame, whoever hides it.
	# Aboard the ship there is no land to show.
	_minimap.modulate.a = 0.0 if sheet or world.in_flight() or _level_cards.covers(_minimap) else 1.0
	# Between the panels.
	_boss_bar.pivot_offset = Vector2(_boss_bar.size.x * 0.5, 0.0)
	_boss_bar.scale = Vector2.ONE * (BOSS_BAR_SHRUNK if sheet else 1.0)
	var under_boss: bool = _boss_bar.is_visible_in_tree() and not (_parts["boss_bar"] as HudPart).moved()
	_sheet.set_strip_top(_boss_bar.get_global_rect().end.y + 6.0 if under_boss else StatSheet.TOP)
	var at := _sheet.get_global_mouse_position()
	if sheet and Gamepad.active:
		at = _pad.point(_pad_entries(), at)
	elif not sheet:
		_pad.reset()
	var spot := []
	if sheet:
		_sheet.update(shown)
		_update_switcher()
		_sheet.set_run(_owned(shown, p), _timer_label.text, _difficulty_label.text,
			_difficulty_label.get_theme_color("font_color"))
		_sheet.hover(at)
	# A click on an arrow is not a shot as well.
	Gamepad.click_on_sheet = sheet and not Gamepad.active and _sheet.on_arrow(at)
	if pointing:
		spot = _pointed(at)
		if not spot.is_empty():
			var about := shown if _sheet.covers(at) or _abilities.get_global_rect().has_point(at) else p
			Hooks.emit("sheet.tip", {"player": about, "tip": spot[0]})
	if spot.is_empty():
		_tip.point({}, Rect2())
	else:
		_tip.point(spot[0], spot[1], spot[2])


## The purse of `p` as the sheet writes it; `seen`: whose purse the HUD counts, its numbers roll the same there.
func _owned(p: Player, seen: Player) -> String:
	var parts := PackedStringArray()
	if p == seen:
		parts.append(_gold_label.text)
		for id: String in _currency_labels:
			if (_currency_labels[id] as Label).visible:
				parts.append((_currency_labels[id] as Label).text)
	else:
		parts.append(tr("HUD_GOLD") % int(p.gold))
		for id: String in _currency_labels:
			var def: CurrencyDef = Content.currencies[id]
			var amount := int(world.currencies.of(p, id))
			if amount > 0 or def.always:
				parts.append("%s %d" % [tr(def.name_key), amount])
	return "  ·  ".join(parts)


## What the gamepad's cursor goes over.
func _pad_entries() -> Array:
	var out: Array = _sheet.entries()
	out.append_array(_tips.keys())
	out.append(_barrier_label)
	out.append((_parts["difficulty"] as HudPart).control)
	return out


## On the open sheet the d-pad moves a cursor over what has a tip, and B closes the sheet.
func _input(event: InputEvent) -> void:
	if not Gamepad.active or _sheet == null or not _sheet.visible or menu_open or console_open \
			or not (event is InputEventJoypadButton and event.pressed):
		return
	var button := (event as InputEventJoypadButton).button_index
	if PadNav.DIRECTIONS.has(button):
		_pad.step(PadNav.DIRECTIONS[button], _pad_entries())
	elif button == JOY_BUTTON_B:
		_sheet_on = false
	else:
		return
	Gamepad.take(event)
	get_viewport().set_input_as_handled()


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
## Puts the crosshair at a point of the screen, for a camera whose middle is not where the hero aims (ViewControl);
## null: back to the middle.
func place_crosshair(at: Variant) -> void:
	var holder := _aim
	if at is Vector2:
		if _crosshair_home == null:
			_crosshair_home = holder.position
		holder.global_position = at
	elif _crosshair_home != null:
		holder.position = _crosshair_home
		_crosshair_home = null


func tip_at(at: Vector2) -> Dictionary:
	var spot := _pointed(at)
	return spot[0] if not spot.is_empty() else {}


## What is at this spot: [its tip, its place on the screen, whether it is an entry of a list at the side], or [].
func _pointed(at: Vector2) -> Array:
	if _sheet.visible and _sheet.covers(at):
		var listed := _sheet.entry_at(at)
		var about := _sheet.tip_at(at)
		return [about, listed.get_global_rect(), not _sheet.in_strip(listed)] if not about.is_empty() else []
	for entry: Control in _tips:
		if entry.is_visible_in_tree() and entry.get_global_rect().has_point(at):
			return [(_tips[entry] as Callable).call(), entry.get_global_rect(), false]
	var p := seen_player()
	if p == null:
		return []
	var danger: Control = (_parts["difficulty"] as HudPart).control
	if danger.is_visible_in_tree() and danger.get_global_rect().has_point(at):
		return [threat_tip(), danger.get_global_rect(), false]
	if _effects.is_visible_in_tree():
		var hit := _effects.effect_at(at)
		if not hit.is_empty() and p.effects.has(hit[0]):
			return [HoverTip.of_effect(Effects.defs()[hit[0]], p.effects[hit[0]]), hit[1], false]
	if _barrier_label.is_visible_in_tree() and _barrier_label.get_global_rect().has_point(at):
		var barriers := HoverTip.of_barriers(p.barrier)
		if not barriers.is_empty():
			return [barriers, _barrier_label.get_global_rect(), false]
	return []


## Combat mode: a hit taken (health or barrier lost), a shot or an ability keeps it on.
## Calm parts dim; a hit also lights the screen edge towards the nearest enemy.
func _update_combat(p: Player, barrier: float, delta: float) -> void:
	var life := p.hp + barrier
	if _last_life >= 0.0 and life < _last_life - 0.01 and p.alive:
		_combat_left = COMBAT_HOLD
		# Another's camera looks elsewhere than they do.
		var enemy: Variant = world.bot_find_enemy(p.position) if p.is_local else null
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
	_calm[2].modulate.a = maxf(_calm_alpha, TIMER_DIM)
	# Money coming in is seen in a fight too: a barrel is often shot open.
	if _purses.values().any(func(purse: PurseCount) -> bool: return purse.busy()):
		_calm[0].modulate.a = 1.0


## Whether the HUD is in combat mode (for tests).
func in_combat() -> bool:
	return _combat_left > 0.0


## The language changed: what is not written every frame is written again, and what only passes is taken away.
func _retext() -> void:
	for toast_label in _toasts.get_children():
		toast_label.queue_free()
	_pickup.visible = false
	_captions.clear()
	_journey_label.forget()
	_objectives.forget()
	if world:
		refresh_items()


func refresh_items() -> void:
	for c in _items_box.get_children():
		c.queue_free()
	_tips.clear()
	var p := seen_player()
	if p == null:
		return
	var shown := Content.visible_items(p.items)
	for item_id: String in shown:
		var def: ItemDef = Content.items[item_id]
		var icon := HudWidgets.ItemIcon.new(def, shown[item_id])
		_items_box.add_child(icon)
		var count := int(shown[item_id])
		_tips[icon] = func() -> Dictionary: return HoverTip.of_item(def, count, "", p.stats, StatLevels.of_item(def, count, p.raised))
	_shown = shown_player()
	_shown_kit = _kit(_shown)
	_refresh_abilities(_shown)
	if _sheet.visible:
		_sheet.refresh(_shown)


## The band at the bottom: the item's icon, name in its rarity colour, its short phrase and what it raised by how much.
## text: said in place of what it raised, and for how long, seconds.
func pickup(def: ItemDef, text: String = "", seconds: float = 3.0) -> void:
	if Hooks.emit("hud.pickup", {"world": world, "hud": self, "item": def, "cancel": false}).get("cancel", false):
		return
	var p := world.local_player if world else null
	var stacks: int = p.items.get(def.id, 1) if p else 1
	# The card of a level may have been a rarer one than the ability is: then it is told as an item of that rarity.
	var card := StatLevels.last_taken(p, def) if p else ""
	var rarity := def.rarity if card in ["", StatLevels.RARITIES[0]] else card
	var color := Content.rarity_color(rarity)
	for c in _pickup_icon.get_children():
		c.queue_free()
	var icon := HudWidgets.ItemIcon.new(def, 1, HudWidgets.PickupLook.ICON)
	icon.color = color
	icon.mark = Content.rarity_mark(rarity)
	_pickup_icon.add_child(icon)
	var tier := HudWidgets.PickupLook.tier_of(rarity)
	_pickup_rarity.text = Content.rarity_name(rarity).to_upper()
	_pickup_rarity.visible = tier > 0
	_pickup_rarity.add_theme_color_override("font_color", Color(color, 0.85))
	_pickup_name.text = Describe.label(def.name_key, def.id).to_upper()
	if def.levels:
		_pickup_name.text += " · " + Describe.level(stacks).to_upper()
	_pickup_name.add_theme_color_override("font_color", color)
	var rose: Array = p.last_raised.get(def.id, [0, "", 1]) if p else [0, "", 1]
	_pickup_text.text = text if text != "" else Describe.short(def, stacks, p.stats if p else {},
		LevelCards.levels(def, p) if p and def.levels else {}, rose[1] if rose[0] == stacks else "",
		rose[2] if rose[0] == stacks else 1)
	_pickup_text.visible = _pickup_text.text != ""  # _arrange hides it where there is no room
	var long := _pickup_text.get_theme_font("font").get_string_size(_pickup_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		_pickup_text.get_theme_font_size("font_size")).x > PICKUP_TEXT
	_pickup_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	_pickup_text.custom_minimum_size.x = PICKUP_TEXT if long else 0.0
	# A wrapped label's height is that of the width it has now: left at none, the first long text makes a tower.
	_pickup_text.size.x = _pickup_text.custom_minimum_size.x
	_pickup_text.update_minimum_size()
	_pickup.visible = true
	_pickup.modulate.a = 1.0
	_pickup.reset_size()
	_pickup_look.arrive(tier, color, _pickup)
	if _pickup_tween:
		_pickup_tween.kill()
	_pickup_tween = _pickup.create_tween()
	_pickup_tween.tween_interval(seconds)
	_pickup_tween.tween_property(_pickup, "modulate:a", 0.0, 0.6)
	_pickup_tween.tween_callback(func() -> void: _pickup.visible = false)


## A shard of a dead star has made this of an ability: what it does now, long enough to be read.
func varied(def: ItemDef) -> void:
	var p := world.local_player if world else null
	pickup(def, Describe.plain(Describe.item_text(def, int(p.items.get(def.id, 1)) if p else 1,
		LevelCards.levels(def, p) if p else {})), 8.0)


## The bar in order: weapons and other abilities, movement skills, what works by itself, the special.
func _refresh_abilities(p: Player) -> void:
	for c in _bar_entries:
		c.queue_free()
	_bar_entries.clear()
	_slots.clear()
	# The movement skills' box, or what a mod has put in its place.
	var kept := _abilities.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	var levels := Abilities.owned(p.items)
	var specials: Array[Control] = []
	var has_movement := false
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var slot := HudWidgets.AbilitySlot.new(def, AbilityBinds.tag_text(id) if p.is_local else "", int(levels.get(id, 1)))
		slot.owner_player = p
		slot.reload_level = p.level_of(id, "reload")
		slot.power = Power.of_ability(id, p.items, p.character)
		_bar_entries.append(slot)
		if def.movement:
			_movement.add_child(slot)
			has_movement = true
		elif def.special:
			specials.append(slot)
		else:
			_abilities.add_child(slot)
		_slots[id] = slot
		_tips[slot] = func() -> Dictionary:
			var tip := HoverTip.of_ability(def, p.items, p.stats, p.raised, p.character)
			var lines: PackedStringArray = tip.stats
			for line: Dictionary in def.tallied(p):
				lines.append(str(line.get("text", "")))
			tip.stats = lines
			return tip
	_movement.visible = has_movement
	for c: Node in kept:
		_abilities.move_child(c, -1)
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
	_bar_entries.append(_passives)
	for item_id: String in passives:
		var def: ItemDef = Content.items[item_id]
		var level := int(passives[item_id])
		var icon := HudWidgets.PassiveIcon.new(def, level, int(p.items.get(def.counts, 0)))
		if not def.mana_stats.is_empty():
			icon.bonus_level = p.item_level(item_id, def.mana_stats.keys()[0])
			icon.neutral_level = p.item_level(item_id, "mana_neutral")
		icon.power = Power.of_grown(def, level, p.items, p.character)
		_passives.add_child(icon)
		_tips[icon] = func() -> Dictionary: return HoverTip.of_skill(def, level, StatLevels.of_item(def, level, p.raised),
			p.character, p.items)


## `seen`: whose weapon winds up round the crosshair. The bar is of _shown.
func _update_abilities(seen: Player, delta: float) -> void:
	var charge := 0.0
	for id: String in seen.ability_state:
		var held := (Content.abilities[id] as AbilityDef).weapon
		if held and held.winding(seen.ability_state[id]):
			charge = held.charge_of(float(seen.ability_state[id][WeaponDef.GAUGE]),
				(Content.abilities[id] as AbilityDef).charge_at(seen.level_of(id, "charge_time")))
	_charge.show_charge(charge, delta)
	var p := _shown
	var out := Abilities.weapon_out(p.ability_state)
	var winding := Abilities.winding(p.ability_state)
	var levels := Abilities.owned(p.items)
	for id: String in _slots:
		var s: Variant = p.ability_state.get(id)
		if s == null:
			continue
		var def: AbilityDef = Content.abilities[id]
		# What a mod holds back looks like what lacks its weapon, and costs what it would cost now.
		var terms := Abilities.check(p, def, int(levels.get(id, 1)))
		_slots[id].update(s, p.mana, delta, def.armed and (out or winding and def.weapon == null) or terms.cancel,
			terms.mana)
	if _passives:
		for icon: HudWidgets.PassiveIcon in _passives.get_children():
			icon.update(p.mana / maxf(p.stats["max_mana"], 1.0))


## The other players: name and a health stroke; dim when dead.
func _update_team() -> void:
	for peer: int in world.players:
		var p: Player = world.players[peer]
		if p == world.local_player:
			continue
		if not _team.has(peer):
			var row := InkPanel.make(Vector4(26, 0, 26, 6), Vector2(0, 8), peer % 7, Vector4(40, 0, 0, 0))
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 0)
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(box)
			var head := HBoxContainer.new()
			head.add_theme_constant_override("separation", 10)
			head.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(head)
			var name_label := HudStyle.caption(20)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(name_label)
			var health := HudStyle.caption(20, Color(UiStyle.bone, 0.75))
			head.add_child(health)
			var bar := HudWidgets.ThinBar.new(UiStyle.hp, 8)
			bar.custom_minimum_size.x = 140
			bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			box.add_child(bar)
			# What a health bar cannot say: dead, being revived, only watching.
			var state := HudStyle.caption(15, UiStyle.dim)
			box.add_child(state)
			_team_box.add_child(row)
			_team[peer] = {"strip": row, "name": name_label, "health": health, "bar": bar, "state": state}
		var t: Dictionary = _team[peer]
		var team := TeamLook.of(world, peer)
		# The list is of one's own: another team's players show only where their health may be seen.
		(t.strip as Control).visible = TeammateInfo.health_shown(p)
		(t.name as Label).add_theme_color_override("font_color", TeamLook.color_of(team) if team else UiStyle.bone)
		var watched := world.spectator != null and world.spectator.target() == p
		(t.name as Label).text = ("▶ " if watched else "") + (TeamLook.sign_of(team) + " " if team else "") \
			+ p.player_name.to_upper()
		(t.state as Label).text = TeammateInfo.status(p).to_upper()
		(t.state as Label).visible = not p.alive
		(t.health as Label).text = str(ceili(p.hp)) if p.alive and TeammateInfo.health_shown(p) else ""
		var share: float = p.hp / maxf(p.stats.get("max_health", 100.0), 1.0) if p.alive else 0.0
		(t.bar as HudWidgets.ThinBar).set_ratio(share)
		(t.bar as HudWidgets.ThinBar).set_color(UiStyle.blood if share < HudStyle.LOW_HP else UiStyle.hp)
		(t.health as Label).modulate = UiStyle.blood if p.alive and share < HudStyle.LOW_HP else Color.WHITE
		(t.strip as Control).modulate.a = 1.0 if p.alive else 0.45
	for peer: int in _team.keys():
		if not world.players.has(peer):
			(_team[peer].strip as Control).queue_free()
			_team.erase(peer)


## Puts `mark` by the difficulty at the top right, for what stays true of it (an alarm that is up).
func add_danger_mark(mark: Control) -> void:
	_difficulty_label.get_parent().add_child(mark)


func toast(text: String, color: Color = UiStyle.bone) -> void:
	var ctx := {"world": world, "hud": self, "text": text, "color": color, "cancel": false}
	Hooks.emit("hud.toast", ctx)
	if ctx.cancel:
		return
	var words := str(ctx.text).to_upper()
	var shown := _toasts.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	# The same words again are counted, not stacked.
	for old: Node in shown:
		if old.get_meta("words", "") == words:
			var times := int(old.get_meta("times")) + 1
			old.set_meta("times", times)
			(old as Label).text = "%s  ×%d" % [words, times]
			_toasts.move_child(old, -1)
			_fade_toast(old)
			return
	if shown.size() >= TOASTS_MOST:
		(shown[0] as Node).queue_free()
	var label := HudStyle.caption(22, ctx.color)
	label.add_theme_color_override("font_outline_color", UiStyle.ink)
	label.add_theme_constant_override("outline_size", 5)
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the column narrows on a small screen
	label.set_meta("words", words)
	label.set_meta("times", 1)
	_toasts.add_child(label)
	_fade_toast(label)


func _fade_toast(label: Label) -> void:
	if label.has_meta("tween"):
		(label.get_meta("tween") as Tween).kill()
	label.modulate.a = 1.0
	var tw := label.create_tween().set_ignore_time_scale()  # news come in a pause too
	tw.tween_interval(2.8)
	tw.tween_property(label, "modulate:a", 0.0, 0.5)
	tw.tween_callback(label.queue_free)
	label.set_meta("tween", tw)


## News wait while the planet's name is across the sky or the character sheet lies over their place, and the
## enemies' names keep clear of the planet's.
func _update_under_title() -> void:
	var title := world.get_node_or_null("PlanetTitle") as PlanetTitle
	enemy_bars.keep_clear = title.area() if title else Rect2()
	# A trader's panel stands where the bars of the top and the strip of items are.
	_trading = has_node("TradePanel")
	for bar: Control in [_boss_bar, _evacuation_bar, _flight_bar, _items_box]:
		bar.modulate.a = 0.0 if _trading else 1.0
	var wait := title != null or _sheet.visible or _trading
	_toasts.modulate.a = 0.0 if wait else 1.0
	for c: Node in _toasts.get_children():
		var tw: Tween = c.get_meta("tween", null)
		if tw and tw.is_valid():
			if wait and tw.is_running():
				tw.pause()
			elif not wait and not tw.is_running():
				tw.play()


## The end of a run begins: all of the HUD but the captions goes, and `screen` comes under the results.
func add_ending(screen: EndingScreen) -> void:
	_ending = true
	_votes = []
	for c: Control in _root.get_children():
		if c != run_screen and c != _captions:
			c.modulate.a = 0.0
	for c: Node in _toasts.get_children():
		var tw: Tween = c.get_meta("tween", null)
		if tw and tw.is_valid():
			tw.pause()
	screen.held = func() -> bool: return menu_open or console_open
	_root.add_child(screen)
	_root.move_child(screen, run_screen.get_index())


## Whether a run's ending plays over the picture, before its results.
func film_playing() -> bool:
	return _ending and not run_screen.visible


func end_ending() -> void:
	_ending = false
	_votes = []
	for c: Control in _root.get_children():
		c.modulate.a = 1.0


## `over`: how much the results dim what is behind them, 0 for the usual way.
func show_run_summary(summary: Dictionary, over: float = 0.0) -> void:
	_center.text = ""
	_center_band.visible = false
	_pickup.visible = false
	run_screen.lobby_button.visible = world.lobby_available
	run_screen.over_picture(over)
	run_screen.records = Profile.records_of(str(world.run_record.get("run_id", "")))
	run_screen.show_summary(summary, world.local_player.player_name if world.local_player else "")
	if not _votes.is_empty():
		var since := (Time.get_ticks_msec() - int(_votes[3])) / 1000.0
		run_screen.set_votes(_votes[0], _votes[1], maxf(float(_votes[2]) - since, 0.0))
		_votes = []
	if not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_restart_votes(ready_count: int, total: int, time_left: float) -> void:
	if _ending and not run_screen.visible:
		_votes = [ready_count, total, time_left, Time.get_ticks_msec()]
	run_screen.set_votes(ready_count, total, time_left)


## The next run has started.
func hide_run_summary() -> void:
	if not run_screen.visible:
		return
	run_screen.visible = false
	if not menu_open and not console_open and not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A number with an edge of ink, for what stands on no slab.
static func _edged(size: int, color: Color = UiStyle.bone) -> Label:
	var l := HudStyle.caption(size, color)
	l.add_theme_color_override("font_outline_color", UiStyle.ink)
	l.add_theme_constant_override("outline_size", 6)
	return l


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
