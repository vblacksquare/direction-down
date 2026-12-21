class_name UiUtil
## Layout helpers for UI built in code.


## Pins `c` to an anchor preset with its top-left corner at `offset` from that anchor point.
## The control then grows right and down to its minimum size, at any window size.
## (Setting `position` instead uses parent coordinates and pushes anchored controls off screen.)
static func place(c: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = Control.GROW_DIRECTION_END
	c.grow_vertical = Control.GROW_DIRECTION_END
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x
	c.offset_bottom = offset.y
