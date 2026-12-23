class_name PadGlyphs
## The names of the gamepad's buttons in hints, Xbox or PlayStation (Settings.pad_glyphs; "auto" goes by the pad's
## name). The game's fonts have no PlayStation shapes: in key tags and on the wheel they are drawn (draw_tag).

const XBOX := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "LS",
	JOY_BUTTON_RIGHT_STICK: "RS", JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu"}
const PLAYSTATION := {JOY_BUTTON_A: "✕", JOY_BUTTON_B: "○", JOY_BUTTON_X: "□", JOY_BUTTON_Y: "△",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options"}
const DPAD := {JOY_BUTTON_DPAD_UP: "↑", JOY_BUTTON_DPAD_DOWN: "↓", JOY_BUTTON_DPAD_LEFT: "←",
	JOY_BUTTON_DPAD_RIGHT: "→"}
## The tag of an ability that is on the wheel.
const WHEEL_TAG := "\uE000"
const PS_NAMES: Array[String] = ["playstation", "dualsense", "dualshock", "sony", "ps3", "ps4", "ps5"]


static func playstation() -> bool:
	match int(Settings.values.pad_glyphs):
		1:
			return false
		2:
			return true
	var name := Input.get_joy_name(Gamepad.device).to_lower()
	return PS_NAMES.any(func(part: String) -> bool: return name.contains(part))


static func button(index: int) -> String:
	if DPAD.has(index):
		return "D-pad " + DPAD[index]
	var names: Dictionary = PLAYSTATION if playstation() else XBOX
	return names.get(index, str(index))


## What to show for a gamepad binding; "—" for none.
static func text(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return button((e as InputEventJoypadButton).button_index)
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		if m.axis == JOY_AXIS_TRIGGER_LEFT:
			return "L2" if playstation() else "LT"
		if m.axis == JOY_AXIS_TRIGGER_RIGHT:
			return "R2" if playstation() else "RT"
		var side := "PAD_STICK_LEFT" if m.axis <= JOY_AXIS_LEFT_Y else "PAD_STICK_RIGHT"
		var vertical := m.axis == JOY_AXIS_LEFT_Y or m.axis == JOY_AXIS_RIGHT_Y
		var arrow := ("↓" if m.axis_value > 0.0 else "↑") if vertical else ("→" if m.axis_value > 0.0 else "←")
		return "%s %s" % [String(TranslationServer.translate(side)), arrow]
	return "—"


## "колесо (LB)": how an ability without a button of its own is reached.
static func wheel_text() -> String:
	return String(TranslationServer.translate("PAD_ON_WHEEL")) % text(Binds.pad_of(PadWheel.ACTION))


## Draws the text of a key tag that no font has: a PlayStation shape or the wheel. False: draw it as text.
static func draw_tag(on: CanvasItem, tag: Rect2, key: String, color: Color) -> bool:
	var c := tag.get_center()
	var r := tag.size.y * 0.3
	match key:
		"✕":
			on.draw_line(c - Vector2(r, r), c + Vector2(r, r), color, 2.0, true)
			on.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), color, 2.0, true)
		"○":
			on.draw_arc(c, r * 1.1, 0.0, TAU, 20, color, 2.0, true)
		"□":
			on.draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), color, false, 2.0)
		"△":
			on.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 1.2), c + Vector2(r * 1.2, r),
				c + Vector2(-r * 1.2, r), c + Vector2(0, -r * 1.2)]), color, 2.0, true)
		WHEEL_TAG:
			on.draw_arc(c, r * 1.1, 0.0, TAU, 20, color, 1.5, true)
			for k in 4:
				on.draw_circle(c + Vector2.RIGHT.rotated(TAU * k / 4.0) * r * 1.1, 1.8, color)
		_:
			return false
	return true
