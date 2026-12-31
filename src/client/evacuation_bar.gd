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
	if _course.text == "":
		_course.text = _holders(view)
	_course.visible = _course.text != ""
	if view.gunless():
		_update_swallowed(view, p, stage)
		return
	match stage:
		"charge":
			_say("HUD_EVACUATION_CHARGE", "")
		"open":
			var about_zone := "HUD_EVACUATION_ZONE_ABOUT"
			if Journey.goes_on(view.world.level_info()):
				about_zone = "HUD_EVACUATION_ZONE_ABOUT_LAST" if Journey.next_is_end(view.world.level_info()) \
					else "HUD_EVACUATION_ZONE_ABOUT_JOURNEY"
			_say("HUD_EVACUATION_ZONE", about_zone)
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
			_count(view, kills)


func _count(view: EvacuationView, kills: bool) -> void:
	var left := view.time_left()
	# Red, and marked for who can't tell: the time kills.
	_time.text = ("! " if kills and Access.marks() else "") + EvacuationView.time_text(left)
	_time.modulate = UiStyle.blood if kills else Color.WHITE
	if ceili(left) != _shown:
		_shown = ceili(left)
		# Cut short, the last seconds are struck by the ship instead (EvacuationView).
		if _shown in range(1, TICKS + 1) and not view.state.hurried:
			Sfx.play("countdown_tick")


## The words of a way off without a gun: what falls, and where to be.
func _update_swallowed(view: EvacuationView, p: Player, stage: String) -> void:
	match stage:
		"charge":
			_say(view.title(), "HUD_COLLAPSE_SOON")
		"open":
			_say(view.title(), "HUD_COLLAPSE_COMING")
		"burning":
			_say(view.title(), "HUD_COLLAPSE_END")
		"leaving":
			var kills := Evacuation.fog_kills(view.state, view.clock)
			var about := "HUD_COLLAPSE_KILLS" if kills else "HUD_COLLAPSE_COMING"
			if p == view.world.local_player and p.motor.get("holding", false):
				about = "HUD_COLLAPSE_HOLDING"
			elif Evacuation.in_zone(view.state, p.position):
				about = "HUD_COLLAPSE_ALL_INSIDE" if view.state.hurried else "HUD_COLLAPSE_INSIDE"
			_say(view.title(), about)
			# How far the dock still is, for whoever has to get there.
			if view.dock(p) != null:
				var at: Vector3 = view.dock(p)
				_about.text += " · " + Describe.t("PING_METRES") % roundi(p.position.distance_to(at))
			_count(view, kills)


## Who holds the boss point, by name ("" for nobody, and for this player alone: the line above says it).
func _holders(view: EvacuationView) -> String:
	var own := view.world.local_player
	if own and view.state.get("holding", []) == [own.peer_id]:
		return ""
	# By the names the server sent: one who has left the game holds it still.
	var names: Array = view.state.get("holders", [])
	return Describe.t("HUD_HOLD_WHO") % ", ".join(names) if not names.is_empty() else ""


func _say(title: String, about: String) -> void:
	_title.text = tr(title).to_upper()
	_about.text = tr(about) if about != "" else ""


func _line(font_size: int, color: Color) -> Label:
	var label := HudStyle.caption(font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the HUD narrows the bar between the corners
	add_child(label)
	return label
