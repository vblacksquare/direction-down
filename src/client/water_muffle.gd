class_name WaterMuffle
extends Node
## Client: a light low pass over the whole mix (the Master bus) while the eye is under water, and for a moment as the
## player plunges into it, for the water is too shallow to close over his head. The sound of the place is dulled more
## on a bus of its own (Soundscape). Child of the UnderwaterView.

const OPEN_HZ := 20000.0
## Light on purpose: blows, warnings and the music stay clear.
const UNDER_HZ := 2000.0
## Seconds a plunge is heard for.
const PLUNGE := 0.9
## How fast it closes and opens, a second.
const RATE := 14.0

## How much of it there is now, 0 to 1.
var amount := 0.0
var _view: UnderwaterView
var _plunge := 0.0
var _filter: AudioEffectLowPassFilter


func _init(view: UnderwaterView) -> void:
	name = "Muffle"
	_view = view


## The player has fallen into water. power: as of the splash.
func plunge(power: float) -> void:
	_plunge = maxf(_plunge, minf(power, 1.0))


func _process(delta: float) -> void:
	step(MatchClock.real_delta(delta))


func step(delta: float) -> void:
	var want := 1.0 if _view.depth > 0.0 else smoothstep(0.0, 0.6, _plunge)
	_plunge = maxf(_plunge - delta / PLUNGE, 0.0)
	amount = lerpf(amount, want, 1.0 - exp(-RATE * delta))
	if want == 0.0 and amount < 0.01:
		amount = 0.0
		_remove()
		return
	if _filter == null:
		_filter = AudioEffectLowPassFilter.new()
		# Before the limiter, which has the last word.
		AudioServer.add_bus_effect(0, _filter, 0)
	# Even steps to the ear.
	_filter.cutoff_hz = OPEN_HZ * pow(UNDER_HZ / OPEN_HZ, amount)


func _exit_tree() -> void:
	amount = 0.0
	_plunge = 0.0
	_remove()


func _remove() -> void:
	if _filter == null:
		return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _filter:
			AudioServer.remove_bus_effect(0, i)
			break
	_filter = null
