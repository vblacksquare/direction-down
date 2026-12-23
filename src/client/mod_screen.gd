class_name ModScreen
extends Modal
## A page of a mod's own (ModApi.screen), over the game or the menu. While it is open the mouse is free and the hero
## takes no input; Esc, gamepad B and its button close it, and the gamepad reaches every control in it by focus.
##
## ModScreen.open(id, data) shows one (the same one again is built anew), ModScreen.close_screen(id) takes it away,
## screen.refresh(data) builds its body again.

static var _open: Dictionary = {}

var id := ""
var data: Dictionary = {}
var _mouse := Input.MOUSE_MODE_VISIBLE
var _covered: Node


## Null on a computer with no screen, or for a page nobody registered.
static func open(p_id: String, p_data: Dictionary = {}) -> ModScreen:
	var spec: Dictionary = Content.screens.get(p_id, {})
	if spec.is_empty():
		Mods.report("screen: no screen \"%s\"%s" % [p_id, ModCheck.hint(p_id, Content.screens.keys())])
		return null
	close_screen(p_id)
	var world := ModMessages.world
	var hud: CanvasLayer = world.hud if is_instance_valid(world) else null
	var page := ModScreen.new()
	page.id = p_id
	page.data = p_data
	_open[p_id] = page
	if hud:
		hud.add_child(page)
	else:
		var layer := CanvasLayer.new()
		layer.layer = 11
		(Engine.get_main_loop() as SceneTree).root.add_child(layer)
		page.tree_exited.connect(layer.queue_free)
		layer.add_child(page)
	return page


## The open page `p_id`, or null.
static func find(p_id: String) -> ModScreen:
	var page: Variant = _open.get(p_id)
	return page if is_instance_valid(page) and not (page as Node).is_queued_for_deletion() else null


## Closes `p_id`; "": every one.
static func close_screen(p_id: String = "") -> void:
	for key: String in _open.keys():
		if p_id == "" or key == p_id:
			var page := find(key)
			_open.erase(key)
			if page:
				page.close()


func _ready() -> void:
	var spec: Dictionary = Content.screens[id]
	build(spec.title_key, spec.width)
	add_button("SCREEN_CLOSE", close).name = "Close"
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var world := ModMessages.world
	if is_instance_valid(world) and world.hud and not world.hud.menu_open:
		world.hud.menu_open = true
		_covered = world.hud
	refresh(data)


## Builds the body again, with new data.
func refresh(p_data: Dictionary) -> void:
	data = p_data
	Modal.clear(body)
	var spec: Dictionary = Content.screens[id]
	if (spec.build as Callable).is_valid():
		(spec.build as Callable).call(body, data, self)


func close() -> void:
	if is_queued_for_deletion():
		return
	if is_instance_valid(_covered):
		_covered.menu_open = false
	Input.mouse_mode = _mouse
	_open.erase(id)
	queue_free()


## Esc is the page's while it is up, not the in-game menu's.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("toggle_mouse"):
		get_viewport().set_input_as_handled()
		close()
