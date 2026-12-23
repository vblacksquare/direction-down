class_name PadWheel
extends Control
## The ability wheel of a gamepad: every ability and mod action the hero has, those without a button of their
## own first, so there is no limit on their number. Held open with its button (LB); the right stick points at
## one, letting the button go uses it, B puts the wheel away. A slot button (triggers, RB, Y, d-pad left and
## right) pressed on a pointed entry gives it that button; d-pad up and down turn the pages. The match goes on
## meanwhile: the hero walks, only the camera stands still.

const ACTION := "pad_wheel"
const PAGE := 8
const RADIUS := 190.0
const ICON := 46.0
const DEAD := 0.5
## Physics ticks a press made for an entry lasts.
const PRESS_TICKS := 2
const SLOT_BUTTONS := [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_Y, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

var page := 0
## The entry pointed at, -1 for none.
var pointed := -1
## The actions on it: ability actions and mod actions.
var entries: Array[String] = []
var _open := false
## Actions pressed for an entry: action -> physics ticks left; -1 stays down until it is chosen again.
var _pressing: Dictionary = {}
var _triggers: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	visible = false


func is_open() -> bool:
	return _open


func _hero() -> Player:
	var p := Gamepad.player
	if not is_instance_valid(p) or not p.alive or p.world == null or p.world.run_over or p.sheet_open \
			or not Gamepad.controls_hero():
		return null
	return p


func _physics_process(_delta: float) -> void:
	for action: String in _pressing.keys():
		if _pressing[action] > 0:
			_pressing[action] -= 1
			if _pressing[action] == 0:
				_let_go(action)
	var p := _hero()
	if p == null:
		release_all()
		close()
		return
	if not _open:
		if Gamepad.just_pressed(ACTION):
			open(p)
		return
	# Held: letting go chooses. Switched (Settings.toggle_wheel): the next press does.
	var done := Gamepad.just_pressed(ACTION) if Settings.values.toggle_wheel else not Gamepad.pressed(ACTION)
	if done:
		var chosen := entries[pointed] if pointed >= 0 and pointed < entries.size() else ""
		close()
		if chosen != "":
			use(chosen)


func open(p: Player) -> void:
	entries = entries_of(p)
	page = 0
	pointed = -1
	_open = true
	visible = true
	queue_redraw()


func close() -> void:
	if _open:
		_open = false
		visible = false


## What the hero can put on the wheel: what has no button first.
static func entries_of(p: Player) -> Array[String]:
	var loose: Array[String] = []
	var bound: Array[String] = []
	var actions: Array[String] = []
	for id: String in p.ability_state:
		AbilityBinds.ensure(id)
		actions.append(AbilityBinds.action(id))
	for id: String in Content.shared_actions:
		actions.append((Content.actions[id] as ActionDef).action())
	for a in actions:
		if Binds.pad_of(a) == null:
			loose.append(a)
		else:
			bound.append(a)
	loose.append_array(bound)
	return loose


## Presses the action of an entry, as a button of its own would. One that works while held stays down until
## it is chosen again.
func use(action: String) -> void:
	if _pressing.has(action):
		_let_go(action)
		return
	_pressing[action] = -1 if _is_held(action) else PRESS_TICKS
	Input.action_press(action)


func release_all() -> void:
	for action: String in _pressing.keys():
		_let_go(action)


func _let_go(action: String) -> void:
	_pressing.erase(action)
	Input.action_release(action)


static func _is_held(action: String) -> bool:
	if action.begins_with(Binds.ABILITY_PREFIX):
		var def: AbilityDef = Content.abilities.get(action.substr(Binds.ABILITY_PREFIX.length()))
		return def != null and def.hold
	var mod_action: ActionDef = Content.actions.get(action.trim_prefix(ActionDef.PREFIX))
	return mod_action != null and mod_action.hold


func _process(_delta: float) -> void:
	if not _open:
		return
	var stick := Gamepad.stick(true)
	if stick.length() > DEAD:
		var at := page * PAGE + sector(stick)
		pointed = at if at < entries.size() else -1
	queue_redraw()


## Which of the PAGE places a stick points at: 0 up, then clockwise.
static func sector(stick: Vector2) -> int:
	return posmod(roundi(atan2(stick.x, -stick.y) / (TAU / PAGE)), PAGE)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventJoypadButton and event.pressed:
		var button: int = event.button_index
		if button == JOY_BUTTON_B:
			_use_up(event)
			close()
		elif button == JOY_BUTTON_DPAD_UP or button == JOY_BUTTON_DPAD_DOWN:
			_use_up(event)
			var pages := maxi(ceili(float(entries.size()) / PAGE), 1)
			page = posmod(page + (1 if button == JOY_BUTTON_DPAD_DOWN else -1), pages)
			pointed = -1
		elif button in SLOT_BUTTONS:
			_use_up(event)
			_assign(Binds.pad_button(button))
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var down: bool = event.axis_value > Gamepad.AXIS_USED
		if down:
			_use_up(event)
			if not _triggers.get(event.axis, false):
				_assign(Binds.pad_axis(event.axis))
		_triggers[event.axis] = down


func _use_up(event: InputEvent) -> void:
	Gamepad.take(event)
	get_viewport().set_input_as_handled()


## Gives the pointed entry this button; what had it takes the entry's old place.
func _assign(e: InputEvent) -> void:
	if pointed < 0 or pointed >= entries.size():
		return
	var action := entries[pointed]
	Binds.rebind_pad(action, e)
	entries = entries_of(Gamepad.player)
	pointed = entries.find(action)
	page = pointed / PAGE
	var p := Gamepad.player
	if p.world.hud:
		p.world.hud.refresh_items()


func _draw() -> void:
	var c := size * 0.5
	draw_circle(c, RADIUS + 62.0, Color(UiStyle.ink, 0.72))
	draw_circle(c, RADIUS - 62.0, Color(UiStyle.ink, 0.6))
	var font := HudStyle.display()
	for k in PAGE:
		var i := page * PAGE + k
		var at := c + Vector2.UP.rotated(TAU * k / PAGE) * RADIUS
		var lit := i == pointed
		draw_circle(at, 38.0, UiStyle.spirit if lit else Color(UiStyle.raised, 0.9))
		if i >= entries.size():
			continue
		_draw_entry(at, entries[i], lit)
		var bound := Binds.pad_of(entries[i])
		if bound != null:
			var key := PadGlyphs.text(bound)
			var w := maxf(font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0, 20.0)
			var tag := Rect2(at.x - w * 0.5, at.y + 30.0, w, 18.0)
			draw_rect(tag, UiStyle.bone)
			if not PadGlyphs.draw_tag(self, tag, key, UiStyle.ink):
				HudWidgets.centered(self, tag, key, 14, UiStyle.ink)
	var name := Binds.action_name(entries[pointed]).to_upper() if pointed >= 0 and pointed < entries.size() \
		else tr("PAD_WHEEL_PICK").to_upper()
	HudWidgets.centered(self, Rect2(c - Vector2(125, 14), Vector2(250, 28)), name, 20, UiStyle.bone)
	if entries.size() > PAGE:
		HudWidgets.centered(self, Rect2(c + Vector2(-60, 20), Vector2(120, 20)),
			"%d / %d" % [page + 1, ceili(float(entries.size()) / PAGE)], 16, UiStyle.text_dim)
	var hint := tr("PAD_WHEEL_HINTS") % PadGlyphs.button(JOY_BUTTON_B)
	HudWidgets.centered(self, Rect2(c + Vector2(-300, RADIUS + 70.0), Vector2(600, 22)), hint, 15, UiStyle.text_dim)


func _draw_entry(at: Vector2, action: String, lit: bool) -> void:
	var color := UiStyle.ink if lit else UiStyle.bone
	var id := action.substr(Binds.ABILITY_PREFIX.length()) if action.begins_with(Binds.ABILITY_PREFIX) else ""
	var def: AbilityDef = Content.abilities.get(id) if id != "" else null
	var tex: Texture2D = HudStyle.icon(def.mod_id, def.id) if def else null
	if tex:
		draw_texture_rect(tex, Rect2(at - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON)), false,
			Color.WHITE if HudStyle.is_picture(tex) else color)
	else:
		HudWidgets.centered(self, Rect2(at - Vector2(30, 14), Vector2(60, 28)),
			HudStyle.monogram(Binds.action_name(action)), 18, color)
