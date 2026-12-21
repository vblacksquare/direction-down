class_name GlassPanel
extends MarginContainer
## A HUD strip of smoked glass (glass.gdshader) that holds other controls. Only the strip itself
## uses the shader: the children draw normally on top of it.

enum Fade { NONE, RIGHT, LEFT, BOTH }

const SHADER := preload("res://src/client/glass.gdshader")

static var _white: ImageTexture


## `margins`: left, top, right, bottom. Leave room on the faded side, as it is see-through there.
static func make(fade: Fade, solid: float = 0.72, margins: Vector4 = Vector4(12, 8, 12, 10)) -> GlassPanel:
	var g := GlassPanel.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("fade_mode", int(fade))
	mat.set_shader_parameter("solid", solid)
	g.material = mat
	g.add_theme_constant_override("margin_left", int(margins.x))
	g.add_theme_constant_override("margin_top", int(margins.y))
	g.add_theme_constant_override("margin_right", int(margins.z))
	g.add_theme_constant_override("margin_bottom", int(margins.w))
	return g


## Hides the light line along the top edge.
func no_line() -> GlassPanel:
	(material as ShaderMaterial).set_shader_parameter("line_color", Color(1, 1, 1, 0))
	return self


func _draw() -> void:
	# A textured rect, so that UV runs 0..1 across the strip for the fade and the line.
	if _white == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	draw_texture_rect(_white, Rect2(Vector2.ZERO, size), false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
