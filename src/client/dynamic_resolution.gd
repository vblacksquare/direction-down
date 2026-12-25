class_name DynamicResolution
extends Node
## Client: holds the frame rate the player asked for by drawing the world at a lower resolution while the graphics card
## falls behind, and at the chosen one again when it has time to spare. Only the 3D scale changes: the interface is
## always drawn at full resolution (Graphics.apply_scale picks the upscaler).
##
## It judges half a second of frames at once, by their middle values, so a single long frame changes nothing. A step
## down needs a frame longer than the target allows and a graphics card that was busy for most of it: when the
## processor is what is slow, fewer pixels would not help. A step up is taken when the card's time says the larger
## picture fits. It is also tried after a while of frames on time whatever the card's time says, because a card with
## little to do slows its clock and then takes longer per pixel than it would in a hurry. A step up that had to be
## taken back is not tried again until the card's time falls, or much later.

## The scales it steps through, each about three quarters of the pixels of the one before. The first is the setting's
## own render scale; none of the others is above it, and it never goes below the last.
const STEPS: Array[float] = [0.86, 0.75, 0.67, 0.6]
## Seconds of frames judged at once.
const WINDOW := 0.5
## Frames ignored after a step and at the start of a match: the buffers are made anew, things appear.
const SETTLE := 1.0
## Windows in a row that miss before a step down; one is enough when it misses by far.
const DOWN_WINDOWS := 2
const FAR_OVER := 1.5
## Seconds of time to spare before a step up.
const UP_AFTER := 4.0
## Seconds of frames on time before a step up is tried whatever the card's time says.
const PROBE_AFTER := 20.0
## The wait after a step up that did not fit, if the card's time does not fall; it doubles each time, up to the longest.
const RETRY_AFTER := 120.0
const RETRY_MAX := 960.0
## A frame longer than this many budgets is a miss.
const OVER := 1.06
## The card is what made it long if it took at least this share of the budget.
const BUSY := 0.85
## A step up must promise to stay under this share of the budget.
const SPARE := 0.8
## A step down within this many seconds of a step up means that step up was a mistake.
const WATCH := 5.0

## Whether there is a picture to hold the frame rate of now: a match on screen, not loading.
var _playing: Callable
var _controller := Controller.new()
var _last_usec := 0
var _measuring := false


func _init(playing: Callable = Callable()) -> void:
	_playing = playing
	name = "DynamicResolution"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_window().size_changed.connect(Graphics.forget_screen)
	get_window().focus_entered.connect(Graphics.forget_screen)


func _exit_tree() -> void:
	_hold(1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_POSITION_CHANGED or what == NOTIFICATION_WM_DPI_CHANGE:
		Graphics.forget_screen()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	var on := bool(Settings.values.dynamic_resolution) and Graphics.has_renderer() \
		and (not _playing.is_valid() or bool(_playing.call()))
	var rid := get_viewport().get_viewport_rid()
	if on != _measuring:
		_measuring = on
		RenderingServer.viewport_set_measure_render_time(rid, on)
		_controller.restart()
	if not on:
		_hold(1.0)
		return
	if frame_ms <= 0.0:
		return
	_controller.base = float(Settings.values.render_scale)
	_controller.sample(frame_ms, RenderingServer.viewport_get_measured_render_time_gpu(rid), budget_ms())
	_hold(_controller.scale())


func _hold(scale: float) -> void:
	if is_equal_approx(scale, Graphics.held_scale):
		return
	Graphics.held_scale = scale
	if is_inside_tree():
		Graphics.apply_scale(get_viewport())


## Milliseconds a frame may take: the chosen frame rate, but no more than the screen shows with vsync on or the frame
## limit allows — nothing is gained by drawing a smaller picture for frames that could not come faster.
static func budget_ms() -> float:
	var rate := float(Settings.values.target_fps)
	if bool(Settings.values.vsync):
		var refresh := Graphics.refresh_rate()
		if refresh > 0.0:
			rate = minf(rate, refresh)
	if int(Settings.values.max_fps) > 0:
		rate = minf(rate, float(Settings.values.max_fps))
	return 1000.0 / maxf(rate, 1.0)


## The decisions, apart from the engine (tools/tests/dynamic_resolution.gd feeds it frames of its own).
class Controller:
	## The setting's own render scale.
	var base := 1.0
	## How many steps below `base` it draws now.
	var level := 0
	var _frames := PackedFloat32Array()
	var _cards := PackedFloat32Array()
	var _time := 0.0
	var _settle := SETTLE
	var _misses := 0
	var _spare := 0.0
	var _met := 0.0
	## The card's time under which the step up that did not fit is worth another try, and else how long to wait.
	var _failed_under := INF
	var _retry := RETRY_AFTER * 0.5
	var _card_before_up := 0.0
	var _since_up := INF


	func restart() -> void:
		level = 0
		_failed_under = INF
		_retry = RETRY_AFTER * 0.5
		_since_up = INF
		_settle_again()


	## The scales it may take with this render scale, the largest first.
	func scales() -> Array[float]:
		var out: Array[float] = [base]
		for step: float in STEPS:
			# A step too close to the one before would cost a change for nothing.
			if step < out[-1] - 0.04:
				out.append(step)
		return out


	func scale() -> float:
		var list := scales()
		return list[mini(level, list.size() - 1)]


	## One frame: how long it took, how much of that the graphics card worked on it (0: the card does not tell) and
	## what it may take, all in milliseconds.
	func sample(frame_ms: float, card_ms: float, budget: float) -> void:
		if _settle > 0.0:
			_settle -= frame_ms / 1000.0
			return
		_frames.append(frame_ms)
		_cards.append(card_ms)
		_time += frame_ms / 1000.0
		if _time < WINDOW or _frames.size() < 3:
			return
		var seconds := _time
		var frame := _middle(_frames)
		var card := _middle(_cards)
		_frames.clear()
		_cards.clear()
		_time = 0.0
		_judge(frame, card, budget, seconds)


	func _judge(frame: float, card: float, budget: float, seconds: float) -> void:
		var list := scales()
		level = mini(level, list.size() - 1)
		_since_up += seconds
		if frame > budget * OVER and (card <= 0.0 or card > budget * BUSY):
			_spare = 0.0
			_met = 0.0
			_misses += 1
			if level < list.size() - 1 and (_misses >= DOWN_WINDOWS or frame > budget * FAR_OVER):
				level += 1
				if _since_up < WATCH:
					_failed_under = _card_before_up * 0.9
					_retry = minf(_retry * 2.0, RETRY_MAX)
					_since_up = INF
				_settle_again()
			return
		_misses = 0
		if level == 0 or frame > budget * OVER:
			_spare = 0.0
			return
		_met += seconds
		var larger := card * pow(list[level - 1] / list[level], 2.0)
		_spare = _spare + seconds if card > 0.0 and larger < budget * SPARE else 0.0
		var wait := PROBE_AFTER if card < _failed_under else _retry
		if _spare >= UP_AFTER or _met >= wait:
			level -= 1
			_since_up = 0.0
			_card_before_up = card
			_settle_again()


	func _settle_again() -> void:
		_frames.clear()
		_cards.clear()
		_time = 0.0
		_misses = 0
		_spare = 0.0
		_met = 0.0
		_settle = SETTLE


	static func _middle(values: PackedFloat32Array) -> float:
		var sorted := values.duplicate()
		sorted.sort()
		return sorted[sorted.size() / 2]
