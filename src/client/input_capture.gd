class_name InputCapture
## Client: what mods have taken of the input (World.capture_input): the game gets none of it until it is given back.
## Several at once, each under an id of its own: "move" (walking, jump, sprint, crouch), "look" (turning the camera by
## mouse, stick and aim assist), "actions" (abilities, interaction and the hero's other keys) and "cursor" (the mouse is
## free and points; the hero still plays by whatever is not taken). Everything is given back when a level or the run
## ends and when a mod is reloaded. Esc, pause, chat and the console always stay the player's.

const KEYS: PackedStringArray = ["move", "look", "actions", "cursor"]
const MOVES: PackedStringArray = ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint", "crouch"]
## Never taken: the player can always pause, leave, talk and reach the console.
const KEPT: PackedStringArray = ["pause", "toggle_mouse", "console", "chat", "show_cursor"]

## The wheel's turns come as presses too, and unlike them pass through the menus to the match (Control's
## mouse_force_pass_scroll_events).
const WHEEL: Array[MouseButton] = [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]

## Id -> what it takes (the keys of KEYS that are true).
static var _taken: Dictionary = {}
## Key -> whether anybody takes it, kept for the reads of every frame.
static var _held: Dictionary = {}
## The mouse was freed here and is to be caught again.
static var _freed := false


## `what`: {"move", "look", "actions", "cursor"}, bools. The same id again replaces what it took.
static func take(id: String, what: Dictionary) -> void:
	if id == "":
		push_warning("[mods] capture_input: an id is needed")
		return
	for key: Variant in what:
		if str(key) not in KEYS:
			push_warning("[mods] capture_input %s: unknown \"%s\"%s" % [id, key, ModCheck.hint(str(key), Array(KEYS))])
	var own := {}
	for key: String in KEYS:
		if bool(what.get(key, false)):
			own[key] = true
	_taken[id] = own
	_count()


static func release(id: String) -> void:
	if _taken.erase(id):
		_count()


static func clear() -> void:
	if not _taken.is_empty():
		_taken.clear()
		_count()


## Whether anybody takes `key` now.
static func holds(key: String) -> bool:
	return _held.has(key)


## Whether the hero is deaf to this input action.
static func blocks(action: String) -> bool:
	if _held.is_empty():
		return false
	if action in MOVES:
		return _held.has("move")
	return _held.has("actions") and action not in KEPT


## Whether the mouse has to be looked after (apply_mouse).
static func wants_mouse() -> bool:
	return _freed or _held.has("cursor")


## Client, every frame while wants_mouse(): the mouse is free while somebody takes "cursor", whatever a menu that
## closed meanwhile made of it; after that it is caught again if nothing else holds it.
static func apply_mouse(world: World) -> void:
	if world.is_bot:
		return
	if _held.has("cursor"):
		_freed = true
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	_freed = false
	if not world.run_over and not menu_over(world) and not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Whether this press on the match gives it the free mouse back: a click, and nothing open that needs the cursor.
static func catches(event: InputEvent, world: World) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index not in WHEEL and not world.run_over and not menu_over(world) \
		and not _held.has("cursor") and not (world.local_player and world.local_player.sheet_open)


## Whether a menu, a page or the console is over the match.
static func menu_over(world: World) -> bool:
	return world.hud != null and (world.hud.menu_open or world.hud.console_open)


static func _count() -> void:
	_held = {}
	for own: Dictionary in _taken.values():
		_held.merge(own)
