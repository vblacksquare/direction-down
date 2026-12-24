class_name ConsoleWindow
extends CanvasLayer
## The console on screen: a slab over the upper half with what was answered, the line being typed and what it can become.
## Its key (action "console") opens and closes it anywhere in the game, Esc closes it; Tab completes, the arrows go through
## the lines entered before. While it is open the hero stands still: the mouse is not captured.

const MAX_HISTORY := 100
const MAX_SHOWN := 12
const HEIGHT := 0.5

var console: Console
var _root: Page
var _log: RichTextLabel
var _hint: Label
var _line: LineEdit
var _history: Array[String] = []
var _at := 0
## Whether the mouse goes back to the game on closing.
var _recapture := false
## Tab pressed again goes on through these: {"from", "options", "index"}.
var _cycle: Dictionary = {}


func _init(p_console: Console) -> void:
	console = p_console
	name = "ConsoleWindow"
	layer = 100


func _ready() -> void:
	_root = Page.new()
	_root.window = self
	_root.add_to_group(PadNav.GROUP)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # a click must not reach the game, which would take the mouse
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slab := InkPanel.make(Vector4(28, 16, 28, 18), Vector2(0, 12), 31, Vector4(20, 20, 20, 0))
	slab.color = Color(UiStyle.ink, 0.94)
	_root.add_child(slab)
	slab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slab.anchor_bottom = HEIGHT
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	slab.add_child(box)
	_log = RichTextLabel.new()
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.focus_mode = Control.FOCUS_CLICK
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log)
	_hint = Label.new()
	_hint.add_theme_color_override("font_color", UiStyle.text_dim)
	_hint.clip_text = true
	box.add_child(_hint)
	_line = LineEdit.new()
	_line.placeholder_text = "CONSOLE_PLACEHOLDER"
	_line.max_length = Console.MAX_LINE
	_line.keep_editing_on_text_submit = true
	_line.caret_blink = true
	_line.text_submitted.connect(_enter)
	_line.text_changed.connect(func(_t: String) -> void:
		_cycle = {}
		_show_hint())
	box.add_child(_line)
	console.answered.connect(show_answer)
	_root.visible = false
	Relang.watch(self, func() -> void:
		if _root.visible:
			_show_hint())


func is_open() -> bool:
	return _root.visible


func open() -> void:
	_root.visible = true
	_recapture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_hud(true)
	_line.grab_focus()
	_show_hint()


func close() -> void:
	_root.visible = false
	_line.release_focus()
	_set_hud(false)
	var world := ModMessages.world
	if _recapture and world and not world.run_over:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_recapture = false


func show_answer(text: String, failed: bool = false) -> void:
	_log.push_color(UiStyle.blood.lightened(0.25) if failed else UiStyle.text)
	_log.add_text(text + "\n")
	_log.pop()


func _set_hud(on: bool) -> void:
	if ModMessages.world and ModMessages.world.hud:
		ModMessages.world.hud.console_open = on


func _process(_delta: float) -> void:
	if not is_open():
		return
	# A run that begins meanwhile takes the mouse, and with it the keys.
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_recapture = true
	_set_hud(true)
	if get_viewport().gui_get_focus_owner() not in [_line, _log]:
		_line.grab_focus()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if event.is_action_pressed("console"):
		# In somebody else's text field the key is a letter ("ё" on a Russian keyboard).
		var field := get_viewport().gui_get_focus_owner() as LineEdit
		if field and field != _line:
			return
		get_viewport().set_input_as_handled()
		if is_open():
			close()
		else:
			open()
	elif is_open() and key and key.pressed:
		_key(key)


func _key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_ESCAPE:
			close()
		KEY_TAB:
			complete(-1 if key.shift_pressed else 1)
		KEY_UP:
			_recall(-1)
		KEY_DOWN:
			_recall(1)
		KEY_PAGEUP, KEY_PAGEDOWN:
			var bar := _log.get_v_scroll_bar()
			bar.value += bar.page * (0.8 if key.keycode == KEY_PAGEDOWN else -0.8)
		_:
			return
	get_viewport().set_input_as_handled()


func _enter(line: String) -> void:
	line = line.strip_edges()
	_line.clear()
	_cycle = {}
	_show_hint()
	if line == "":
		return
	if _history.is_empty() or _history.back() != line:
		_history.append(line)
		if _history.size() > MAX_HISTORY:
			_history.pop_front()
	_at = _history.size()
	if line == "clear":
		_log.clear()
		return
	_log.push_color(UiStyle.spirit)
	_log.add_text("> " + line + "\n")
	_log.pop()
	console.submit(line)


func _recall(step: int) -> void:
	_at = clampi(_at + step, 0, _history.size())
	_put(_history[_at] if _at < _history.size() else "")
	_cycle = {}
	_show_hint()


func _put(text: String) -> void:
	_line.text = text
	_line.caret_column = text.length()


## Writes the next (or, with -1, the last) of what the word can become.
func complete(step: int = 1) -> void:
	if _cycle.is_empty():
		_cycle = Commands.complete(_line.text, ModMessages.world)
		_cycle["index"] = -1 if step > 0 else 0
		_cycle["head"] = _line.text.left(_cycle.from)
	var options: Array[String] = _cycle.options
	if options.is_empty():
		_cycle = {}
		return
	_cycle.index = posmod(_cycle.index + step, options.size())
	var word: String = options[_cycle.index]
	_put(_cycle.head + ("\"%s\"" % word if " " in word else word) + (" " if options.size() == 1 else ""))
	if options.size() == 1:
		_cycle = {}
	_show_hint()


## Under the log: what the word can become, or how the command is written.
func _show_hint() -> void:
	var text := _line.text
	if text.strip_edges() == "":
		_hint.text = tr("CONSOLE_HELP")
		return
	var last := text.get_slice(";", text.get_slice_count(";") - 1)
	var given := Commands.words(last)
	var def := Commands.find(given[0][0]) if not given.is_empty() else null
	var options: Array[String] = _cycle.options if not _cycle.is_empty() else Commands.complete(text, ModMessages.world).options
	var shown := "   ".join(options.slice(0, MAX_SHOWN)) + ("   …" if options.size() > MAX_SHOWN else "")
	_hint.text = shown if def == null or (given.size() == 1 and not last.ends_with(" ")) else def.usage() + ("     " + shown if shown != "" else "")


## What is on screen, a screen of its own for the gamepad (PadNav).
class Page:
	extends Control

	var window: ConsoleWindow

	func pad_back() -> void:
		window.close()
