class_name HudPart
extends RefCounted
## One named part of the HUD (Hud.part): what a mod hides, moves or replaces. The game goes on updating its own
## control, so a hidden or replaced part costs nothing to bring back, and parts don't depend on each other.
##
## A replacement and a moved part are shown and dimmed when the game would show and dim the original (not while dead,
## under the open sheet, without a boss...).

## The game's own control: restyle it (theme overrides, modulate's colour, custom_minimum_size...).
var control: Control
## What a mod put in its place, or null.
var replacement: Control
var hidden := false
## The parts inside this one's block.
var nested: Array[HudPart] = []

var _root: Control
## A part taken out of its block goes under this one: the sheet and the end screen stay on top.
var _below: Control
## Holds the game's controls that were replaced, out of sight.
var _stash: Control
## The control of the block this part sits in (the health inside the vitals), or null.
var _outer: Control
## Takes the part's place once a mod touches it.
var _slot: MarginContainer
var _moved := false


func _init(p_control: Control, p_root: Control, p_stash: Control, p_below: Control,
		p_outer: Control = null) -> void:
	control = p_control
	_root = p_root
	_stash = p_stash
	_below = p_below
	_outer = p_outer


func hide() -> void:
	hidden = true
	_take_slot()
	sync()


func show() -> void:
	hidden = false
	sync()


## Pins the part to a point of the screen, `offset` pixels from it; it grows from there into the screen.
func place(preset: Control.LayoutPreset, offset: Vector2 = Vector2.ZERO) -> void:
	_take_slot()
	if _slot.get_parent() != _root:
		_slot.get_parent().remove_child(_slot)
		_root.add_child(_slot)
		_root.move_child(_slot, _below.get_index())
	_moved = true
	_slot.set_anchors_preset(preset)
	_slot.grow_horizontal = _grow(_slot.anchor_left, _slot.anchor_right)
	_slot.grow_vertical = _grow(_slot.anchor_top, _slot.anchor_bottom)
	_slot.offset_left = offset.x
	_slot.offset_right = offset.x
	_slot.offset_top = offset.y
	_slot.offset_bottom = offset.y
	_slot.reset_size()
	sync()


## Shows `c` instead of the game's control, in the same spot and of its own size; place() moves it.
func replace(c: Control) -> void:
	_take_slot()
	# What another mod has put inside this block does not leave the screen with it.
	for inner in nested:
		if inner.replacement and not inner._moved:
			inner._lift()
	if replacement:
		replacement.queue_free()
	else:
		_slot.remove_child(control)
		_stash.add_child(control)
	replacement = c
	if c.get_parent():
		c.get_parent().remove_child(c)
	_slot.add_child(c)
	sync()


func moved() -> bool:
	return _moved


## The control that stands for the part where it is.
func holder() -> Control:
	return _slot if _slot else control


## Takes the part out of its block to the spot it has on the screen now.
func _lift() -> void:
	var at := _slot.global_position - _root.global_position
	place(Control.PRESET_TOP_LEFT, at)
	_outer = null


## The HUD calls this every frame, after it has updated its own controls.
func sync() -> void:
	if _slot == null:
		return
	var on := not hidden
	var alpha := 1.0
	if replacement:
		on = on and control.visible
		alpha = control.modulate.a
	if _moved and _outer:
		on = on and _outer.visible
		alpha *= _outer.modulate.a
	_slot.visible = on
	_slot.modulate.a = alpha


func _take_slot() -> void:
	if _slot:
		return
	_slot = MarginContainer.new()
	_slot.name = str(control.name) + "Slot"
	_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for property: String in ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom", "offset_left",
			"offset_top", "offset_right", "offset_bottom", "grow_horizontal", "grow_vertical",
			"size_flags_horizontal", "size_flags_vertical"]:
		_slot.set(property, control.get(property))
	var parent := control.get_parent()
	var at := control.get_index()
	parent.remove_child(control)
	parent.add_child(_slot)
	parent.move_child(_slot, at)
	_slot.add_child(control)


static func _grow(from: float, to: float) -> Control.GrowDirection:
	if from != to or from == 0.5:
		return Control.GROW_DIRECTION_BOTH
	return Control.GROW_DIRECTION_BEGIN if from == 1.0 else Control.GROW_DIRECTION_END
