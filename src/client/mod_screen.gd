class_name ModScreen
extends Modal
## A page of a mod's own (ModApi.screen), over the game or the menu. While it is open the mouse is free and the hero
## takes no input; Esc, gamepad B and its button close it, and the gamepad reaches every control in it by focus.
##
## Its "kind" (since API 1.18): "modal" (the default) is that page; "panel" lies beside the game, which goes on: it
## frees no mouse and takes no input (World.capture_input does, if the mod wants), and only the mod closes it; "full"
## is the whole screen with nothing of the game's around `body`, closed by Esc or B.
##
## ModScreen.open(id, data) shows one (the same one again is built anew), ModScreen.close_screen(id) takes it away,
## screen.refresh(data) builds its body again.

const KINDS: PackedStringArray = ["modal", "panel", "full"]
## Where a panel lies ("place"): the anchors preset.
const PLACES := {"left": Control.PRESET_CENTER_LEFT, "right": Control.PRESET_CENTER_RIGHT,
	"top": Control.PRESET_CENTER_TOP, "bottom": Control.PRESET_CENTER_BOTTOM, "center": Control.PRESET_CENTER}
const PANEL_WIDTH := 320.0
const PANEL_MARGIN := 24

static var _open: Dictionary = {}

var id := ""
var data: Dictionary = {}
var _mouse := Input.MOUSE_MODE_VISIBLE
var _covered: Node
var kind := "modal"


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
	kind = spec.get("kind", "modal")
	if kind == "panel":
		_build_panel(spec)
		refresh(data)
		return
	if kind == "full":
		_build_full()
	else:
		build(spec.title_key, spec.width)
		add_button("SCREEN_CLOSE", close).name = "Close"
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var world := ModMessages.world
	if is_instance_valid(world) and world.hud and not world.hud.menu_open:
		world.hud.menu_open = true
		_covered = world.hud
	refresh(data)


## A slab at its place that lets everything past it through to the game.
func _build_panel(spec: Dictionary) -> void:
	remove_from_group(PadNav.GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, PANEL_MARGIN)
	add_child(margin)
	var slab := InkPanel.make(Vector4(18, 14, 18, 14), Vector2(8, 8), 17)
	slab.name = "Panel"
	slab.mouse_filter = Control.MOUSE_FILTER_STOP
	slab.custom_minimum_size.x = spec.width
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	slab.add_child(column)
	if tr(spec.title_key) != spec.title_key:
		column.add_child(UiTheme.heading(tr(spec.title_key), 24))
	body = VBoxContainer.new()
	body.name = "Body"
	column.add_child(body)
	margin.add_child(slab)
	var preset: Control.LayoutPreset = PLACES[spec.place]
	margin.set_anchors_preset(preset)
	margin.set_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	var across := Control.GROW_DIRECTION_BOTH
	margin.grow_horizontal = Control.GROW_DIRECTION_END if spec.place == "left" \
		else Control.GROW_DIRECTION_BEGIN if spec.place == "right" else across
	margin.grow_vertical = Control.GROW_DIRECTION_END if spec.place == "top" \
		else Control.GROW_DIRECTION_BEGIN if spec.place == "bottom" else across


## The whole screen for the mod's own, over a dim backdrop.
func _build_full() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := UiTheme.backdrop(0.86)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body = VBoxContainer.new()
	body.name = "Body"
	add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buttons = HBoxContainer.new()
	add_child(buttons)


func pad_back() -> void:
	if kind == "full":
		close()
	else:
		super()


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
	if kind != "panel":
		Input.mouse_mode = _mouse
	_open.erase(id)
	queue_free()


## Esc is the page's while it is up, not the in-game menu's.
func _input(event: InputEvent) -> void:
	if kind != "panel" and is_visible_in_tree() and event.is_action_pressed("toggle_mouse"):
		get_viewport().set_input_as_handled()
		close()
