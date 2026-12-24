class_name ChatView
extends CanvasLayer
## The chat on screen. Closed, the last lines lie over the game for a while and fade. Its key (action "chat",
## Enter) opens the window: the lines to scroll back through, the field to type in, the quick phrases and the
## players to mute; Enter sends, Esc closes. The match goes on meanwhile and the hero stands still, as for the
## console: the mouse is free, so no key moves them. It also holds the wheel of quick phrases (PhraseWheel).
## The setting "chat" hides all of it.

const ACTION := "chat"
## Seconds a line lies on screen before it fades, and how long the fading takes.
const STAYS := 8.0
const FADES := 2.0
## Lines on screen while the window is closed.
const SHOWN := 7
const WIDTH := 430.0
## In a match the window stands over the health, where the lines lie while it is closed: this far from the foot of the
## screen. On a canvas lower than LOW it has the foot of the screen itself.
const FOOT := 190.0
const LOW := 560.0
## Height of the lines in the window, and the least of it.
const LINES := 176.0
const LEAST_LINES := 56.0
## An answer to a command typed here is shown here too for this long.
const ANSWERS_FOR := 3000

var console: Console
var chat: Chat
var wheel: PhraseWheel
## Above the lobby: the closed lines stand at the top, away from its buttons.
var in_lobby := false
var _feed: VBoxContainer
var _page: Page
var _slab: InkPanel
var _log: RichTextLabel
var _line: LineEdit
## Whom a line goes to: everybody, or the team alone. Shown while this player is in a team.
var _channel: Button
var _phrases: HFlowContainer
var _people: HFlowContainer
## [{"label": Label, "at": msec}], oldest first.
var _shown: Array[Dictionary] = []
var _recapture := false
var _answers_until := 0


func _init(p_console: Console = null) -> void:
	console = p_console
	name = "ChatView"
	layer = 9


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_feed = VBoxContainer.new()
	_feed.name = "Feed"
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.alignment = BoxContainer.ALIGNMENT_END
	_feed.add_theme_constant_override("separation", 2)
	add_child(_feed)
	_place_feed()
	_build_page()
	wheel = PhraseWheel.new()
	wheel.view = self
	add_child(wheel)
	if console:
		console.answered.connect(_on_answer)
	Relang.watch(self, _retext)


## The language changed: notices and quick phrases are written again from what Chat keeps of them.
func _retext() -> void:
	if chat == null:
		return
	_log.clear()
	for line in chat.lines:
		_write(line)
	var first := chat.lines.size() - _shown.size()
	if first >= 0:
		for i in _shown.size():
			(_shown[i].label as Label).text = written(chat.lines[first + i])
	if is_open():
		_fill_phrases()
		_fill_people()


## The chat of the server this computer is on, or null when it is on none.
func set_chat(p_chat: Chat) -> void:
	close()
	chat = p_chat
	for row in _shown:
		row.label.queue_free()
	_shown.clear()
	_log.clear()
	if chat:
		chat.added.connect(_on_line)
		chat.people_changed.connect(_fill_people)


## The lines lying over the game fade from now on (the end of a run begins); they are still in the window.
func let_fade() -> void:
	for row in _shown:
		row.at = mini(int(row.at), Time.get_ticks_msec() - int(STAYS * 1000.0))


func set_lobby(on: bool) -> void:
	if in_lobby != on:
		in_lobby = on
		_place_feed()
		_place_page()


static func enabled() -> bool:
	return bool(Settings.values.get("chat", true))


func is_open() -> bool:
	return _page.visible


func open() -> void:
	if chat == null or not enabled() or is_open():
		return
	wheel.close()
	_page.visible = true
	_recapture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_hud(true)
	_channel.visible = _team() != ""
	_fill_phrases()
	_fill_people()
	_place_page()
	_line.grab_focus()
	_log.scroll_to_line(maxi(_log.get_line_count() - 1, 0))


func close() -> void:
	if _page == null or not is_open():
		return
	_page.visible = false
	_line.release_focus()
	_line.clear()
	_set_hud(false)
	var world := ModMessages.world
	if _recapture and world and not world.run_over and not (world.hud and world.hud.menu_open):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_recapture = false


## Sends what is typed and closes; a line that starts with "/" is a command of the console.
func submit(text: String) -> void:
	var line := text.strip_edges()
	if line.begins_with("/") and line.length() > 1 and console:
		_answers_until = Time.get_ticks_msec() + ANSWERS_FOR
		chat.note(line)
		console.submit(line.substr(1))
	elif line != "":
		chat.send(line, to_team())
	close()


func say_phrase(id: String) -> void:
	if chat and enabled():
		chat.send_phrase(id, to_team())


## Whether what is said now goes to the team alone.
func to_team() -> bool:
	return _channel.button_pressed and _team() != ""


## This player's team, "" without one.
static func _team() -> String:
	var world := ModMessages.world
	return world.teams.team_of(world.local_player.peer_id) if world and world.local_player else ""


## The lines as they are on screen now, for tests.
func feed_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for row in _shown:
		if row.label.visible:
			out.append(row.label.text)
	return out


static func colour_of(line: Dictionary) -> Color:
	match line.kind:
		"system":
			return UiStyle.text_dim
		"error":
			return UiStyle.blood.lightened(0.25)
		"note":
			return UiStyle.spirit
		_:
			return UiStyle.bone


static func written(line: Dictionary) -> String:
	var words := Chat.text_of(line)
	if line.kind not in ["say", "phrase"]:
		return words
	# A line of the team says so in words, not by its colour alone.
	var mark := "[%s] " % TranslationServer.translate("CHAT_TEAM") if line.get("team", "") != "" else ""
	return "%s%s: %s" % [mark, line.name, words]


func _write(line: Dictionary) -> void:
	_log.push_color(colour_of(line))
	_log.add_text(written(line) + "\n")
	_log.pop()


func _on_line(line: Dictionary) -> void:
	var colour := colour_of(line)
	_write(line)
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = written(line)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", UiStyle.ink)
	label.add_theme_constant_override("outline_size", 5)
	_feed.add_child(label)
	_shown.append({"label": label, "at": line.at})
	while _shown.size() > SHOWN:
		_shown.pop_front().label.queue_free()


func _on_answer(text: String, failed: bool) -> void:
	if chat and Time.get_ticks_msec() < _answers_until:
		chat.note(text, failed)


func _process(_delta: float) -> void:
	var on := chat != null and enabled()
	var world := ModMessages.world
	# The sheet and a trader's panel are read where the lines would lie, and the film of a run's end has them to itself.
	var covered := world != null and world.hud != null \
		and (world.hud.sheet_shown() or world.hud.has_node("TradePanel") or world.hud.film_playing())
	_feed.visible = on and not is_open() and not covered
	if not on:
		close()
		return
	# In a match the lines leave the middle of a small screen to the game.
	var screen := _feed.get_viewport_rect().size.x
	var wide := WIDTH if in_lobby else minf(WIDTH, screen * 0.4)
	if world != null and world.run_over:
		wide = minf(wide, maxf(screen * 0.5 - 170.0, 160.0))  # beside the card of the run's end, not across it
	if not in_lobby:
		_feed.offset_right = _feed.offset_left + wide
	var now := Time.get_ticks_msec()
	for row in _shown:
		var age := (now - int(row.at)) / 1000.0
		row.label.modulate.a = clampf((STAYS + FADES - age) / FADES, 0.0, 1.0)
		row.label.visible = age < STAYS + FADES
		row.label.custom_minimum_size.x = wide
	if not is_open():
		return
	# A run that begins meanwhile takes the mouse, and with it the keys.
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_recapture = true
	_set_hud(true)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if is_open():
		if key and key.pressed and key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
		elif key and key.pressed and key.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			get_viewport().set_input_as_handled()
			_scroll((-1.0 if key.keycode == KEY_PAGEUP else 1.0) * _log.size.y * 0.8)
	elif chat and enabled() and InputMap.has_action(ACTION) and event.is_action_pressed(ACTION) and _free_to_open():
		get_viewport().set_input_as_handled()
		open()


## Not while something else is being typed, nor with the in-game menu, a trade panel or a page over the screen: there
## the key is theirs.
func _free_to_open() -> bool:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	return not get_tree().get_nodes_in_group(PadNav.GROUP).any(func(screen: Node) -> bool:
		return (screen is Modal or screen is GameMenu or screen is TradePanel) and (screen as Control).is_visible_in_tree())


func _scroll(by: float) -> void:
	_log.get_v_scroll_bar().value += by


func _set_hud(on: bool) -> void:
	var world := ModMessages.world
	if world and world.hud:
		world.hud.console_open = on


func _place_feed() -> void:
	if in_lobby:
		_feed.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_feed.offset_left = -WIDTH * 0.5
		_feed.offset_right = WIDTH * 0.5
		_feed.offset_top = 16.0
		_feed.offset_bottom = 16.0
		_feed.grow_vertical = Control.GROW_DIRECTION_END
	else:
		_feed.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_feed.offset_left = 24.0
		_feed.offset_right = 24.0 + WIDTH
		_feed.offset_top = -FOOT
		_feed.offset_bottom = -FOOT
		_feed.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _build_page() -> void:
	_page = Page.new()
	_page.view = self
	_page.name = "Page"
	_page.add_to_group(PadNav.GROUP)
	_page.mouse_filter = Control.MOUSE_FILTER_STOP  # a click must not reach the game, which would take the mouse
	add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slab = InkPanel.make(Vector4(18, 12, 18, 14), Vector2(0, 12), 37, Vector4(14, 8, 14, 6))
	_slab.color = Color(UiStyle.ink, 0.94)
	_page.add_child(_slab)
	_slab.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_slab.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_page.resized.connect(_place_page)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_slab.add_child(box)
	_log = RichTextLabel.new()
	_log.name = "Log"
	_log.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.focus_mode = Control.FOCUS_CLICK
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log.add_theme_font_size_override("normal_font_size", 15)
	box.add_child(_log)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_line = LineEdit.new()
	_line.name = "Line"
	_line.placeholder_text = "CHAT_PLACEHOLDER"
	_line.max_length = Chat.MAX_TEXT
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.text_submitted.connect(submit)
	row.add_child(_line)
	_channel = _button("CHAT_ALL", func() -> void: pass)
	_channel.name = "Channel"
	_channel.toggle_mode = true
	_channel.visible = false
	_channel.toggled.connect(func(on: bool) -> void: _channel.text = "CHAT_TEAM" if on else "CHAT_ALL")
	row.add_child(_channel)
	var send := _button("CHAT_SEND", func() -> void: submit(_line.text))
	send.name = "Send"
	row.add_child(send)
	var close_button := _button("CHAT_CLOSE", close)
	close_button.name = "Close"
	close_button.set_meta(Sfx.CLICK_META, "ui_back")
	row.add_child(close_button)
	_phrases = HFlowContainer.new()
	_phrases.name = "Phrases"
	box.add_child(_phrases)
	_people = HFlowContainer.new()
	_people.name = "People"
	box.add_child(_people)
	_page.visible = false


## The window is only as high as what is in it, so the fight, the health and the lobby's party stay in sight.
func _place_page() -> void:
	if _slab == null or _page.size.y <= 0.0:
		return
	var foot := 24.0 if in_lobby or _page.size.y < LOW else FOOT
	# Beside the hero in a match, beside the buttons under the stage in the lobby.
	var wide := minf(WIDTH if in_lobby else clampf(_page.size.x * 0.42, WIDTH, WIDTH + 90.0), _page.size.x - 40.0)
	_slab.offset_left = 20.0
	_slab.offset_right = 20.0 + wide
	_slab.offset_top = -foot
	_slab.offset_bottom = -foot
	_slab.custom_minimum_size.x = wide
	_log.custom_minimum_size.y = 0.0
	var rest := _slab.get_combined_minimum_size().y
	_log.custom_minimum_size.y = clampf(_page.size.y - foot - rest - 24.0, LEAST_LINES, LINES)


static func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = key
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	return b


func _fill_phrases() -> void:
	Modal.clear(_phrases)
	for def in PhraseWheel.phrases():
		_phrases.add_child(_button(def.text_key, func() -> void:
			say_phrase(def.id)
			close()))


func _fill_people() -> void:
	if not is_open():
		return
	var focused := get_viewport().gui_get_focus_owner()
	var at := str(focused.get_meta("who")) if focused and focused.has_meta("who") else ""
	Modal.clear(_people)
	var others: Array = Array(chat.people).filter(func(n: String) -> bool: return n != Net.player_name)
	# Somebody muted who has left can still be heard again.
	for who: String in chat.muted:
		if who not in others:
			others.append(who)
	for who: String in others:
		var b := _button("", func() -> void: chat.mute(who, not chat.is_muted(who)))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = tr("CHAT_UNMUTE" if chat.is_muted(who) else "CHAT_MUTE") % who
		b.set_meta("who", who)
		_people.add_child(b)
		if who == at:
			b.grab_focus()


## The window as a gamepad sees it.
class Page extends Control:
	var view: ChatView

	func pad_focus() -> Control:
		return view._line

	func pad_back() -> void:
		view.close()

	## The right stick goes back through the lines.
	func pad_look(stick: Vector2, _zoom: float, delta: float) -> void:
		view._scroll(stick.y * PadNav.SCROLL_SPEED * delta)
