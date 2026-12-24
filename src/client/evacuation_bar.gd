class_name EvacuationBar
extends VBoxContainer
## The way off the planet at the top centre of the HUD, where the boss's health was: what goes on, and the time left
## once somebody wants to leave (EvacuationView).

const WIDTH := 640.0
## The last seconds are counted aloud.
const TICKS := 10

var _title: Label
var _time: Label
var _about: Label
var _course: Label
var _shown := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_constant_override("separation", -4)
	_title = _line(24, UiStyle.bone)
	_time = _line(54, UiStyle.bone)
	_about = _line(18, UiStyle.dim)
	_course = _line(18, UiStyle.spirit)
	visible = false


func update(view: EvacuationView, p: Player) -> void:
	var stage: String = view.state.stage
	visible = stage in ["charge", "open", "leaving", "burning"] and not view.world.run_over
	if not visible:
		return
	_time.visible = stage == "leaving"
	_course.text = view.course()
	_course.visible = _course.text != ""
	match stage:
		"charge":
			_say("HUD_EVACUATION_CHARGE", "")
		"open":
			_say("HUD_EVACUATION_ZONE", "HUD_EVACUATION_ZONE_ABOUT_JOURNEY" if Journey.on()
				else "HUD_EVACUATION_ZONE_ABOUT")
		"burning":
			_say("HUD_EVACUATION_BURN", "")
		"leaving":
			var kills := Evacuation.fog_kills(view.state, view.clock)
			var about := "HUD_EVACUATION_COMING"
			if Evacuation.in_zone(view.state, p.position):
				about = "HUD_EVACUATION_ALL_INSIDE" if view.state.hurried else "HUD_EVACUATION_INSIDE"
			elif kills:
				about = "HUD_EVACUATION_KILLS"
			_say("HUD_EVACUATION_LEAVING", about)
			var left := view.time_left()
			# Red, and marked for who can't tell: the time kills.
			_time.text = ("! " if kills and Access.marks() else "") + EvacuationView.time_text(left)
			_time.modulate = UiStyle.blood if kills else Color.WHITE
			if ceili(left) != _shown:
				_shown = ceili(left)
				# Cut short, the last seconds are struck by the ship instead (EvacuationView).
				if _shown in range(1, TICKS + 1) and not view.state.hurried:
					Sfx.play("countdown_tick")


func _say(title: String, about: String) -> void:
	_title.text = tr(title).to_upper()
	_about.text = tr(about) if about != "" else ""


func _line(font_size: int, color: Color) -> Label:
	var label := HudStyle.caption(font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the HUD narrows the bar between the corners
	add_child(label)
	return label
