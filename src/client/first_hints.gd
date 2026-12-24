class_name FirstHints
extends InkPanel
## HUD: hints for a newcomer (HintDef), one at a time. A hint appears when it is first needed, names the key or
## the gamepad button bound now, goes once the thing was done, and is not shown again: the profile remembers
## it. Settings.hints turns them off. One that was not acted on leaves after a while and comes back later.
## Hook "hint.show" {world, id, text, cancel}.

## Seconds a hint stays without being acted on, and how long it then stays away.
const STAYS := 25.0
const AWAY := 40.0
const WIDTH := 520.0

## The hint on screen, "" for none.
var current := ""
var _label: Label
var _shown_for := 0.0
## Hint id -> seconds until it may show again.
var _away: Dictionary = {}
## Hint id -> its own state through this match.
var _states: Dictionary = {}


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		add_theme_constant_override("margin_" + side, 22)
	for side: String in ["top", "bottom"]:
		add_theme_constant_override("margin_" + side, 6)
	cut = Vector2(8, 8)
	seed = 41
	# Lighter than the panels that stay: it comes and goes over the fight.
	color = Color(UiStyle.ink, 0.78)
	_label = HudStyle.label(17, 600, UiStyle.bone)
	_label.custom_minimum_size.x = WIDTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	visible = false


## What a hint's "when" and "done" may ask of the client's world.
static func enemy_near(world: World, p: Player, reach: float) -> bool:
	var at: Variant = world.bot_find_enemy(p.position) if world.enemy_view else null
	return at != null and p.position.distance_to(at) < reach


## The boss still sleeps at its point, and this mode has one.
static func boss_waiting(world: World) -> bool:
	return world.boss_view != null and world.boss_view.state.stage == "idle" and BossFight.has_point() and not world.in_flight()


static func boss_woken(world: World) -> bool:
	return world.boss_view != null and world.boss_view.state.stage != "idle"


## Metres to the boss's point, INF without one.
static func boss_distance(world: World, p: Player) -> float:
	return p.position.distance_to(world.boss_view.point()) if world.boss_view else INF


## How wide the text is before it wraps (the HUD narrows it on a small canvas).
func set_width(width: float) -> void:
	if _label.custom_minimum_size.x != width:
		_label.custom_minimum_size.x = width
		reset_size()


## Every frame of the HUD. `quiet`: a menu, the sheet or the end screen is over the game.
func update(world: World, p: Player, quiet: bool, delta: float) -> void:
	if not Settings.values.hints or p == null:
		_hide()
		return
	for id: String in _away.keys():
		_away[id] -= delta
		if _away[id] <= 0.0:
			_away.erase(id)
	var defs: Array = Content.hints.values().filter(func(d: HintDef) -> bool: return not Profile.hint_done(d.id))
	defs.sort_custom(func(a: HintDef, b: HintDef) -> bool: return a.order < b.order)
	# What the player has done is learnt, asked for or not.
	for def: HintDef in defs.duplicate():
		if def.done.is_valid() and def.done.call(world, p, _state(def.id)):
			Profile.mark_hint(def.id)
			defs.erase(def)
			if def.id == current:
				_hide()
	if quiet or not p.alive or world.paused:
		visible = false
		return
	var def: HintDef = Content.hints.get(current)
	if def == null:
		_hide()
		for d: HintDef in defs:
			if not _away.has(d.id) and d.when.is_valid() and d.when.call(world, p, _state(d.id)):
				_show(world, p, d)
				return
		return
	_shown_for += delta
	if _shown_for > STAYS:
		_away[current] = AWAY
		_hide()
		return
	_label.text = def.line(world, p)  # the keys may change with the device used
	visible = true


func _state(id: String) -> Dictionary:
	if not _states.has(id):
		_states[id] = {}
	return _states[id]


func _show(world: World, p: Player, def: HintDef) -> void:
	var text := def.line(world, p)
	if Hooks.has_handlers("hint.show"):
		var ctx := Hooks.emit("hint.show", {"world": world, "id": def.id, "text": text, "cancel": false})
		if ctx.cancel:
			_away[def.id] = AWAY
			return
		text = ctx.text
	current = def.id
	_shown_for = 0.0
	_label.text = text
	visible = true
	reset_size()


func _hide() -> void:
	current = ""
	visible = false
