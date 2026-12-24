class_name FlightBar
extends VBoxContainer
## The flight between two planets at the top centre of the HUD (FlightView): where the ship is bound, how to get off it,
## and once somebody stands on the hatch the time until it opens and how many are on it.

const WIDTH := 640.0
## The last seconds are counted aloud.
const TICKS := 10

var _title: Label
var _time: Label
var _about: Label
var _shown := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_constant_override("separation", -4)
	_title = _line(24, UiStyle.bone)
	_time = _line(54, UiStyle.bone)
	_about = _line(18, UiStyle.spirit)
	visible = false


func update(view: FlightView, p: Player) -> void:
	visible = view.on() and not view.world.run_over
	if not visible:
		return
	var left := view.time_left()
	_time.visible = left >= 0.0
	if view.state.stage == "jumping":
		_say(tr("HUD_FLIGHT_JUMP"), "")
		return
	if left < 0.0:
		_shown = 0
		_say(bound_for(view.state.to), tr("HUD_FLIGHT_ABOUT"))
		return
	var count := view.on_hatch()
	var about := tr("HUD_FLIGHT_ON_HATCH") % count
	if p and p.alive and not ShipBay.in_hatch(p.position):
		about += " · " + tr("HUD_FLIGHT_ABOUT")
	_say(tr("HUD_FLIGHT_COUNT"), about)
	_time.text = EvacuationView.time_text(left)
	if ceili(left) != _shown:
		_shown = ceili(left)
		if _shown in range(1, TICKS + 1):
			Sfx.play("countdown_tick")


## "Bound for <planet>", without the name if it has none.
static func bound_for(planet_id: String) -> String:
	var title := PlanetDef.title_of(Content.planets.get(planet_id))
	return Describe.t("HUD_FLIGHT_TITLE") % title if title != "" else Describe.t("HUD_FLIGHT_TITLE_UNKNOWN")


func _say(title: String, about: String) -> void:
	_title.text = title.to_upper()
	_about.text = about


func _line(font_size: int, color: Color) -> Label:
	var label := HudStyle.caption(font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the HUD narrows the bar between the corners
	add_child(label)
	return label
