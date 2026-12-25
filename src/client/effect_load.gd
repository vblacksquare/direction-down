class_name EffectLoad
## Client: thins out and dims decorative effects in a chaotic fight: when many effects are alive or the frames
## take longer than the budget, `level` sinks smoothly towards FLOOR; it rises again only once both are well
## back under (the gap between the two thresholds, and HOLD, keep it from swinging). Danger telegraphs do not
## pass through here, and effects within PROTECT metres of the watched player (hits on him) are never reduced, but for
## those of shots once they come by the hundred (HITS_A_SECOND).
## It multiplies with the "effects intensity" setting.

const FLOOR := 0.25
## Effects asked for at once (live effects divided by `level`): above HIGH it sinks, below LOW it may rise.
const HIGH_COUNT := 60.0
const LOW_COUNT := 35.0
## Frame time over the budget by these factors: above OVER it sinks, below UNDER it may rise.
const OVER := 1.2
const UNDER := 1.05
## Change of `level` per second.
const DOWN_RATE := 0.6
const UP_RATE := 0.2
## Seconds after the last overload before it starts rising.
const HOLD := 1.5
## The frame time is averaged over about this long (s).
const SMOOTHING := 0.5
const MAX_STEP := 0.1
const PROTECT := 3.0
## Hits of shots on the watched player that are drawn: so many at once and so many a second after that. A crowd lands
## hundreds, and what comes on top of these shows nothing more, only a white cloud with him in it.
const HITS_AT_ONCE := 10.0
const HITS_A_SECOND := 24.0

static var level := 1.0
## Where the watched player is.
static var focus := Vector3.INF
static var _frame := 1.0 / 60.0
static var _calm := 0.0
static var _hits := HITS_AT_ONCE


static func reset() -> void:
	level = 1.0
	focus = Vector3.INF
	_frame = 1.0 / 60.0
	_calm = 0.0
	_hits = HITS_AT_ONCE


## One frame: `delta` its length (s), `alive` the effects in the scene, `budget` the frame time aimed at (s).
static func update(delta: float, alive: int, budget: float) -> void:
	if not Settings.values.auto_effects:
		reset()
		return
	# A single hitch (loading, the window dragged) counts for little: no frame as more than twice the budget,
	# and no step longer than MAX_STEP.
	var sample := minf(delta, budget * 2.0)
	delta = minf(delta, MAX_STEP)
	_hits = minf(_hits + HITS_A_SECOND * delta, HITS_AT_ONCE)
	_frame = lerpf(_frame, sample, 1.0 - exp(-delta / SMOOTHING))
	var demand := alive / level
	if demand > HIGH_COUNT or _frame > budget * OVER:
		_calm = 0.0
		level = maxf(level - DOWN_RATE * delta, FLOOR)
	elif demand < LOW_COUNT and _frame < budget * UNDER:
		_calm += delta
		if _calm >= HOLD:
			level = minf(level + UP_RATE * delta, 1.0)
	else:
		_calm = 0.0


## The frame time to aim at: 60 FPS, or less where the frame limit or the screen allows no more.
static func frame_budget() -> float:
	var budget := 1.0 / 60.0
	if int(Settings.values.max_fps) > 0:
		budget = maxf(budget, 1.0 / int(Settings.values.max_fps))
	if Settings.values.vsync:
		var hz := Graphics.refresh_rate()
		if hz > 0.0:
			budget = maxf(budget, 1.0 / hz)
	return budget


## The client's World, every frame.
static func follow(world: World, delta: float) -> void:
	var player := world.view_player()
	focus = player.position + Vector3(0.0, 0.9, 0.0) if player else Vector3.INF
	if not world.paused:
		update(delta, world.decorative_count(), frame_budget())


## Whether an effect touching any of `points` is on the watched player.
static func protected(points: Array) -> bool:
	return points.any(func(p: Vector3) -> bool: return p.distance_to(focus) <= PROTECT)


## Whether to show one more effect of which the player's own settings would show the share `intensity`.
static func roll(points: Array = [], intensity: float = 1.0) -> bool:
	return randf() < intensity * (1.0 if protected(points) else level)


## Whether to show one more hit of a shot at `at`.
static func roll_hit(at: Vector3) -> bool:
	if not Settings.values.auto_effects or not protected([at]):
		return roll([at])
	if _hits < 1.0:
		return false
	_hits -= 1.0
	return true


## How bright to draw an effect, 0.5 to 1 (in steps, so that cached materials stay few).
static func shine(points: Array = []) -> float:
	if protected(points):
		return 1.0
	return snappedf(lerpf(0.5, 1.0, inverse_lerp(FLOOR, 1.0, level)), 0.1)


## A colour dimmed to `amount`, its alpha kept.
static func dim(color: Color, amount: float) -> Color:
	return Color(color.r * amount, color.g * amount, color.b * amount, color.a)
